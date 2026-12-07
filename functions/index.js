/* eslint-disable require-jsdoc */

const admin = require("firebase-admin");

const {
  onCall,
  HttpsError,
} = require("firebase-functions/v2/https");

const {
  setGlobalOptions,
} = require("firebase-functions/v2");

admin.initializeApp();

setGlobalOptions({
  region: "us-central1",
  maxInstances: 5,
});

const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;

// ----------------------------------------------------
// COMMON HELPERS
// ----------------------------------------------------

function clean(value) {
  if (value === null || value === undefined) return "";
  return String(value).trim();
}

function normaliseEmail(value) {
  const email = clean(value).toLowerCase();

  if (
    !email ||
    email === "unknown" ||
    !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
  ) {
    return "";
  }

  return email;
}

function normalisePhone(value) {
  let phone = clean(value);

  if (!phone || phone.toLowerCase() === "unknown") {
    return "";
  }

  phone = phone.replace(/[\s()-]/g, "");

  // Convert Kenyan numbers to international format.
  if (phone.startsWith("07") && phone.length === 10) {
    phone = `+254${phone.substring(1)}`;
  } else if (phone.startsWith("01") && phone.length === 10) {
    phone = `+254${phone.substring(1)}`;
  } else if (phone.startsWith("254") && phone.length === 12) {
    phone = `+${phone}`;
  }

  if (!/^\+[1-9]\d{7,14}$/.test(phone)) {
    return "";
  }

  return phone;
}

function normaliseChannel(value) {
  const channel = clean(value).toLowerCase();

  if (!["sms", "email", "both"].includes(channel)) {
    throw new HttpsError(
        "invalid-argument",
        "Select SMS, email, or both.",
    );
  }

  return channel;
}

function channelNeedsEmail(channel) {
  return channel === "email" || channel === "both";
}

function channelNeedsSms(channel) {
  return channel === "sms" || channel === "both";
}

// ----------------------------------------------------
// ADMIN SECURITY
// ----------------------------------------------------

async function verifyAdmin(request) {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError(
        "unauthenticated",
        "You must sign in first.",
    );
  }

  const uid = request.auth.uid;

  const userSnapshot = await db
      .collection("users")
      .doc(uid)
      .get();

  if (!userSnapshot.exists) {
    throw new HttpsError(
        "permission-denied",
        "Your user profile could not be found.",
    );
  }

  const userData = userSnapshot.data() || {};

  if (clean(userData.role).toLowerCase() !== "admin") {
    throw new HttpsError(
        "permission-denied",
        "Only administrators can access this function.",
    );
  }

  return {
    uid,
    name: clean(userData.name) || "Administrator",
  };
}

// ----------------------------------------------------
// RECIPIENT RESOLUTION
// ----------------------------------------------------

async function getRecipients(options) {
  const audience = clean(options.audience).toLowerCase();
  const channel = normaliseChannel(options.channel);

  const department = clean(options.department);
  const search = clean(options.search).toLowerCase();

  if (!["users", "members", "both"].includes(audience)) {
    throw new HttpsError(
        "invalid-argument",
        "Audience must be users, members, or both.",
    );
  }

  const includeUsers =
    audience === "users" || audience === "both";

  const includeMembers =
    audience === "members" || audience === "both";

  const recipientMap = new Map();

  // LOAD REGISTERED USERS

  if (includeUsers) {
    const usersSnapshot = await db
        .collection("users")
        .get();

    for (const doc of usersSnapshot.docs) {
      const data = doc.data() || {};

      const uid = doc.id;

      const recipient = {
        source: "user",
        sourceId: uid,
        linkedUid: uid,
        name: clean(data.name) || "App User",
        email: normaliseEmail(data.email),
        phone: normalisePhone(data.phone),
        department: clean(data.department),
      };

      recipientMap.set(`uid:${uid}`, recipient);
    }
  }

  // LOAD CHURCH MEMBERS

  if (includeMembers) {
    const membersSnapshot = await db
        .collection("members")
        .get();

    for (const doc of membersSnapshot.docs) {
      const data = doc.data() || {};

      let linkedUid =
        clean(data.userId) ||
        clean(data.authUid) ||
        clean(data.uid);

      if (!linkedUid) {
        const possibleUser = await db
            .collection("users")
            .doc(doc.id)
            .get();

        if (possibleUser.exists) {
          linkedUid = doc.id;
        }
      }

      const recipient = {
        source: "member",
        sourceId: doc.id,
        linkedUid: linkedUid || "",
        name: clean(data.name) || "Church Member",
        email: normaliseEmail(data.email),
        phone: normalisePhone(data.phone),
        department: clean(data.department),
      };

      const key = linkedUid ?
        `uid:${linkedUid}` :
        `member:${doc.id}`;

      const existing = recipientMap.get(key);

      if (existing) {
        recipientMap.set(key, {
          ...existing,
          source: "both",
          sourceId: doc.id,
          linkedUid: linkedUid || existing.linkedUid,
          name: recipient.name || existing.name,
          email: recipient.email || existing.email,
          phone: recipient.phone || existing.phone,
          department:
            recipient.department || existing.department,
        });
      } else {
        recipientMap.set(key, recipient);
      }
    }
  }

  // FILTER RECIPIENTS

  let recipients = Array.from(recipientMap.values());

  if (department) {
    recipients = recipients.filter((recipient) => {
      return (
        recipient.department.toLowerCase() ===
        department.toLowerCase()
      );
    });
  }

  if (search) {
    recipients = recipients.filter((recipient) => {
      const searchable = [
        recipient.name,
        recipient.email,
        recipient.phone,
        recipient.department,
      ].join(" ").toLowerCase();

      return searchable.includes(search);
    });
  }

  // SELECT CHANNEL-ELIGIBLE RECIPIENTS

  const eligible = [];
  let missingEmail = 0;
  let missingPhone = 0;

  for (const recipient of recipients) {
    const hasEmail = Boolean(recipient.email);
    const hasPhone = Boolean(recipient.phone);

    const emailEligible =
      !channelNeedsEmail(channel) || hasEmail;

    const smsEligible =
      !channelNeedsSms(channel) || hasPhone;

    if (channelNeedsEmail(channel) && !hasEmail) {
      missingEmail++;
    }

    if (channelNeedsSms(channel) && !hasPhone) {
      missingPhone++;
    }

    if (emailEligible && smsEligible) {
      eligible.push(recipient);
    }
  }

  return {
    recipients: eligible,
    totalFound: recipients.length,
    eligibleCount: eligible.length,
    missingEmail,
    missingPhone,
    excludedCount: recipients.length - eligible.length,
  };
}

// ----------------------------------------------------
// PREVIEW COMMUNICATION RECIPIENTS
// ----------------------------------------------------

exports.previewCommunicationRecipients = onCall(
    async (request) => {
      await verifyAdmin(request);

      const data = request.data || {};

      const result = await getRecipients({
        audience: data.audience,
        channel: data.channel,
        department: data.department,
        search: data.search,
      });

      return {
        totalFound: result.totalFound,
        eligibleCount: result.eligibleCount,
        missingEmail: result.missingEmail,
        missingPhone: result.missingPhone,
        excludedCount: result.excludedCount,

        recipients: result.recipients.map((recipient) => ({
          name: recipient.name,
          email: recipient.email,
          phone: recipient.phone,
          department: recipient.department,
          source: recipient.source,
        })),
      };
    },
);

// ----------------------------------------------------
// CREATE COMMUNICATION CAMPAIGN
// ----------------------------------------------------

exports.createCommunicationCampaign = onCall(
    {
      timeoutSeconds: 120,
      memory: "512MiB",
    },
    async (request) => {
      const adminUser = await verifyAdmin(request);

      const data = request.data || {};

      const title = clean(data.title);
      const message = clean(data.message);
      const subject = clean(data.subject);

      const channel = normaliseChannel(data.channel);

      const audience = clean(data.audience).toLowerCase();
      const department = clean(data.department);

      if (!title) {
        throw new HttpsError(
            "invalid-argument",
            "Campaign title is required.",
        );
      }

      if (!message) {
        throw new HttpsError(
            "invalid-argument",
            "Message content is required.",
        );
      }

      if (channelNeedsEmail(channel) && !subject) {
        throw new HttpsError(
            "invalid-argument",
            "An email subject is required.",
        );
      }

      if (!["users", "members", "both"].includes(audience)) {
        throw new HttpsError(
            "invalid-argument",
            "Invalid audience selection.",
        );
      }

      const result = await getRecipients({
        audience,
        channel,
        department,
        search: clean(data.search),
      });

      if (result.eligibleCount === 0) {
        throw new HttpsError(
            "failed-precondition",
            "No eligible recipients were found.",
        );
      }

      const campaignRef = db
          .collection("communication_campaigns")
          .doc();

      const campaignData = {
        id: campaignRef.id,
        title,
        message,
        subject,
        channel,
        audience,
        department: department || null,

        status: "draft",

        totalFound: result.totalFound,
        recipientCount: result.eligibleCount,
        missingEmail: result.missingEmail,
        missingPhone: result.missingPhone,
        excludedCount: result.excludedCount,

        createdBy: adminUser.uid,
        createdByName: adminUser.name,

        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      };

      await campaignRef.set(campaignData);

      const recipients = result.recipients;

      for (let start = 0; start < recipients.length; start += 400) {
        const batch = db.batch();

        const chunk = recipients.slice(start, start + 400);

        for (const recipient of chunk) {
          const recipientRef = db
              .collection("communication_recipients")
              .doc();

          batch.set(recipientRef, {
            id: recipientRef.id,
            campaignId: campaignRef.id,

            source: recipient.source,
            sourceId: recipient.sourceId,
            linkedUid: recipient.linkedUid || null,

            name: recipient.name,
            email: recipient.email || null,
            phone: recipient.phone || null,
            department: recipient.department || null,

            status: "pending",

            smsStatus: channelNeedsSms(channel) ?
              "pending" :
              "not_required",

            emailStatus: channelNeedsEmail(channel) ?
              "pending" :
              "not_required",

            attempts: 0,
            createdAt: FieldValue.serverTimestamp(),
            updatedAt: FieldValue.serverTimestamp(),
          });
        }

        await batch.commit();
      }

      return {
        success: true,
        campaignId: campaignRef.id,
        status: "draft",
        recipientCount: result.eligibleCount,
        missingEmail: result.missingEmail,
        missingPhone: result.missingPhone,
        message: "Campaign draft created successfully.",
      };
    },
);

// ----------------------------------------------------
// CREATE MEMBER AUTHENTICATION ACCOUNT
// Supports email, phone, or both.
// ----------------------------------------------------

exports.createMemberAccount = onCall(
    {
      timeoutSeconds: 60,
      memory: "256MiB",
    },
    async (request) => {
      let createdUser = null;

      try {
        // 1. Verify administrator.
        const adminUser = await verifyAdmin(request);

        const data = request.data || {};

        const memberId = clean(data.memberId);
        const suppliedEmail = normaliseEmail(data.email);
        const suppliedPhone = normalisePhone(data.phone);

        if (!memberId) {
          throw new HttpsError(
              "invalid-argument",
              "Member ID is required.",
          );
        }

        if (!suppliedEmail && !suppliedPhone) {
          throw new HttpsError(
              "invalid-argument",
              "The member must have a valid email address or phone number.",
          );
        }

        // 2. Get member record.
        const memberRef = db.collection("members").doc(memberId);
        const memberSnapshot = await memberRef.get();

        if (!memberSnapshot.exists) {
          throw new HttpsError(
              "not-found",
              "Member record not found. Save the member first.",
          );
        }

        const memberData = memberSnapshot.data() || {};

        const memberName = clean(memberData.name);
        const memberEmail = normaliseEmail(memberData.email);
        const memberPhone = normalisePhone(memberData.phone);

        if (!memberName) {
          throw new HttpsError(
              "failed-precondition",
              "Member name is missing.",
          );
        }

        // 3. Verify supplied contact details.
        if (
          suppliedEmail &&
          suppliedEmail !== memberEmail
        ) {
          throw new HttpsError(
              "failed-precondition",
              "The supplied email does not match the member record.",
          );
        }

        if (
          suppliedPhone &&
          suppliedPhone !== memberPhone
        ) {
          throw new HttpsError(
              "failed-precondition",
              "The supplied phone number does not match the member record.",
          );
        }

        if (
          memberData.userId ||
          memberData.authUid ||
          memberData.uid
        ) {
          throw new HttpsError(
              "already-exists",
              "This member already has a linked account.",
          );
        }

        // 4. Prepare Firebase Authentication account.
        const authData = {
          displayName: memberName,
          disabled: false,
        };

        if (suppliedEmail) {
          authData.email = suppliedEmail;
          authData.emailVerified = false;
        }

        if (suppliedPhone) {
          authData.phoneNumber = suppliedPhone;
        }

        // 5. Create Firebase Authentication account.
        createdUser = await admin.auth().createUser(authData);

        const uid = createdUser.uid;

        const userRef = db.collection("users").doc(uid);
        const adminRef = db.collection("users").doc(adminUser.uid);

        // 6. Create user profile and link member.
        await db.runTransaction(async (transaction) => {
          const freshAdmin = await transaction.get(adminRef);
          const freshMember = await transaction.get(memberRef);
          const existingUser = await transaction.get(userRef);

          if (
            !freshAdmin.exists ||
            clean(freshAdmin.data().role).toLowerCase() !== "admin"
          ) {
            throw new HttpsError(
                "permission-denied",
                "Administrator access is no longer valid.",
            );
          }

          if (!freshMember.exists) {
            throw new HttpsError(
                "not-found",
                "Member record no longer exists.",
            );
          }

          if (existingUser.exists) {
            throw new HttpsError(
                "already-exists",
                "A user profile already exists.",
            );
          }

          const freshData = freshMember.data() || {};

          if (
            freshData.userId ||
            freshData.authUid ||
            freshData.uid
          ) {
            throw new HttpsError(
                "already-exists",
                "This member has already been linked.",
            );
          }

          if (
            suppliedEmail &&
            normaliseEmail(freshData.email) !== suppliedEmail
          ) {
            throw new HttpsError(
                "failed-precondition",
                "Member email changed during account creation.",
            );
          }

          if (
            suppliedPhone &&
            normalisePhone(freshData.phone) !== suppliedPhone
          ) {
            throw new HttpsError(
                "failed-precondition",
                "Member phone changed during account creation.",
            );
          }

          // Create users/{uid}.
          transaction.set(userRef, {
            uid: uid,
            name: memberName,
            email: suppliedEmail || null,
            emailLower: suppliedEmail || null,
            phone: suppliedPhone || null,
            department: clean(freshData.department),

            role: "member",
            memberId: memberId,

            accountStatus: "invitation_pending",

            invitationMethod: suppliedEmail ?
              "email" :
              "phone",

            emailVerified: false,
            phoneVerified: false,

            createdAt: FieldValue.serverTimestamp(),
            createdBy: adminUser.uid,
          });

          // Link members/{memberId}.
          transaction.update(memberRef, {
            userId: uid,
            authUid: uid,

            emailLower: suppliedEmail || null,
            phone: suppliedPhone || null,

            accountStatus: "invitation_pending",

            linkedAt: FieldValue.serverTimestamp(),
            linkedBy: adminUser.uid,
            updatedAt: FieldValue.serverTimestamp(),
          });
        });

        console.log("MEMBER ACCOUNT CREATED:", {
          uid: uid,
          memberId: memberId,
          email: suppliedEmail || null,
          phone: suppliedPhone || null,
          createdBy: adminUser.uid,
        });

        return {
          success: true,
          uid: uid,
          memberId: memberId,
          email: suppliedEmail || null,
          phone: suppliedPhone || null,
          role: "member",

          accountStatus: "invitation_pending",

          invitationMethod: suppliedEmail ?
            "email" :
            "phone",

          requiresPhoneVerification: !suppliedEmail && Boolean(suppliedPhone),
        };
      } catch (error) {
        console.error("CREATE MEMBER ACCOUNT ERROR:", {
          message: error.message,
          code: error.code,
          stack: error.stack,
        });

        // Roll back Authentication account if Firestore linking fails.
        if (createdUser) {
          try {
            await admin.auth().deleteUser(createdUser.uid);
          } catch (rollbackError) {
            console.error(
                "MEMBER ACCOUNT ROLLBACK ERROR:",
                rollbackError,
            );
          }
        }

        if (error instanceof HttpsError) {
          throw error;
        }

        if (error.code === "auth/email-already-exists") {
          throw new HttpsError(
              "already-exists",
              "An Authentication account already exists for this email.",
          );
        }

        if (error.code === "auth/phone-number-already-exists") {
          throw new HttpsError(
              "already-exists",
              "An Authentication account already exists for this phone number.",
          );
        }

        throw new HttpsError(
            "internal",
            "Member account creation failed. Check Firebase Functions logs.",
        );
      }
    },
);
