// Cron work: event reminders + light housekeeping.

import type { Env } from "./types";
import { sendMail } from "./mail";
import { eventsNeedingReminder, getEmail, markReminderSent } from "./db";
import { findIdentity, identityForEmail, primaryIdentity } from "./identities";
import { syncAttio } from "./attio";

export async function runScheduled(env: Env): Promise<void> {
  const reminderMin = Number.parseInt(env.INVITE_REMINDER_MINUTES || "0", 10);
  if (reminderMin > 0) {
    const now = Date.now();
    const due = await eventsNeedingReminder(env, now, reminderMin * 60_000);
    for (const ev of due) {
      // Remind the identity involved (invitee for inbound, organizer for own); fall back to primary.
      let identity = findIdentity(env, ev.organizerEmail);
      if (!identity && ev.sourceEmailId) {
        const src = await getEmail(env, ev.sourceEmailId);
        if (src) identity = identityForEmail(env, src);
      }
      if (!identity) identity = primaryIdentity(env);

      const when = new Date(ev.dtstart).toLocaleString("en-US", {
        timeZone: env.CALENDAR_TZ,
      });
      await sendMail(env, {
        from: identity,
        to: identity.address,
        subject: `Reminder: ${ev.summary} at ${when}`,
        text: `"${ev.summary}" starts at ${when}${ev.location ? ` — ${ev.location}` : ""}.`,
      });
      await markReminderSent(env, ev.uid);
    }
  }

  // Attio sync failures leave rows pending for the next run; never block reminders on them.
  try {
    await syncAttio(env);
  } catch (e) {
    console.error("attio sync failed:", e);
  }
}
