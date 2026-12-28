# Attendance Tracker student edition

Review package for `Akshat-405/attendance-tracker`, based on `main` at `c644ac07628bfb4bbea0c80aeb635a1819a9a76d`. It contains the full static site and two SQL migrations. The previous review package, production database, GitHub Pages and deployed Telegram function are separate from this draft.

## What changes

| File | Purpose |
| --- | --- |
| `index.html` | Glass interface, sign-in, signup, password recovery, profile, semester settings and attendance views. Attendance marks and undo no longer call Telegram. |
| `sw.js` | Updated, scope-specific offline cache for the revised app. |
| `supabase/migrations/20261229000000_attendance_semesters.sql` | Adds account-owned semester settings. |
| `supabase/migrations/20261229001000_multi_user_access.sql` | Enforces per-account access to the existing attendance table and enables the app's signup readiness check. |
| `manifest.json` and `icon.svg` | Install metadata and app icon. |

Students sign in with email and password. Name, college and roll number are profile information stored in the user's Supabase Auth metadata. A roll number can contain letters and leading zeroes. The signed-in Supabase user ID determines record ownership.

A new account starts with an empty semester list. **New semester** opens the editor for actual dates, subjects, attendance targets, timetable and holidays. The selector switches between semesters. History shows existing marks even when a timetable entry is removed or a date falls outside the marking range. Reset affects only the displayed marks in the selected semester.

The old odd-semester timetable and calendar are available to the original account and to accounts with legacy attendance rows. December 25, 2026 is the editable marking cutoff, based on the last date in the previous calendar. Existing attendance rows keep their keys. New rows use namespaced session IDs in the existing `subject_id` column. Device-level cancellations and summary target overrides stay on their browser.

## 1. Back up and check the existing project

1. Leave public signups disabled while preparing the rollout. On your existing phone and computer, sync the tracker and verify a recent mark. Close the old tracker and installed copies before production deployment.
2. Export the production schema and data or take a Supabase backup. Verify that the backup is readable and keep it private. Keep a separate browser backup on each device with local-only cancellations or pending attendance edits. Follow the [Supabase backup guide](https://supabase.com/docs/guides/platform/backups).
3. Compare the existing attendance table with the queries below. Confirm that `(user_id, attendance_date, subject_id)` is unique and that `subject_id` accepts the new IDs, which are up to 127 characters. Inspect existing foreign keys, checks or triggers for old subject allowlists. If other clients use the table anonymously, review them before the access migration revokes anonymous access.
4. Check whether Telegram runs through just the `attendance-notify` function or also through a database trigger, webhook or scheduled task. This package removes the browser call. Retire any remaining server-side notification path only after confirming its scope and approval.

```sql
select column_name, data_type, character_maximum_length
from information_schema.columns
where table_schema = 'public' and table_name = 'attendance'
order by ordinal_position;

select conname, pg_get_constraintdef(oid)
from pg_constraint
where conrelid = 'public.attendance'::regclass
order by conname;

select indexname, indexdef
from pg_indexes
where schemaname = 'public' and tablename = 'attendance'
order by indexname;

select policyname, roles, cmd, qual, with_check
from pg_policies
where schemaname = 'public' and tablename = 'attendance'
order by policyname;

select count(*) as rows, min(attendance_date) as first_mark, max(attendance_date) as last_mark
from public.attendance;
```

To export just the old tracker keys on the current browser, run this in the old tracker page's DevTools console. Keep the JSON private and leave the original browser storage in place for import.

```js
const trackerKeys = ['attendanceTracker', 'attendancePending', 'attendanceLastAction'];
const trackerBackup = Object.fromEntries(trackerKeys.map(key => [key, localStorage.getItem(key)]));
const backupUrl = URL.createObjectURL(new Blob([JSON.stringify(trackerBackup, null, 2)], {type:'application/json'}));
const backupLink = Object.assign(document.createElement('a'), {href:backupUrl, download:'attendance-browser-backup.json'});
backupLink.click();
setTimeout(() => URL.revokeObjectURL(backupUrl), 1000);
```

## 2. Set up staging and verify ownership

1. Use a separate Supabase project or staging branch, the existing schema, and synthetic attendance rows for two test accounts. Point the staging site's frontend at the staging URL and publishable key. Keep database credentials and privileged keys out of public files.
2. Apply the two supplied SQL files in filename order. If the first migration was already applied during a supervised test, verify its table and policies before applying the second. Each file commits as a transaction. Compare the counts and date range before and after applying both.
3. Check that each test account can read and change its own marks and semester settings. Check that it cannot read or change the other account's records and that a signed-out visitor cannot read attendance. The restrictive ownership policy applies even when a legacy permissive policy is present. Review any separate RPCs or server functions that use privileged access. See the [Supabase Row Level Security guide](https://supabase.com/docs/guides/database/postgres/row-level-security).
4. Verify the original user's history, create an empty-account semester, and mark or undo a class while offline. Reconnect and verify the queue drains on the correct account. Exercise the planner, holidays, and scoped reset with synthetic data. Confirm that a new account on the same browser starts without the original user's marks or profile.
5. Configure the staging URL in **Authentication → URL Configuration** and use a mail setup that can reach a controlled student test inbox. Verify signup confirmation, sign-in, profile editing, password reset, and sign-out. Check that the browser issues no notification request when attendance is marked. See [Supabase redirect URLs](https://supabase.com/docs/guides/auth/redirect-urls) and [custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp).

## 3. Link the old browser cache to the original account

Cloud attendance already follows the existing Supabase user ID. The old tracker stored some browser data without an account identifier. Before opening the upgraded app under that original account, identify its exact existing user ID in the project's Authentication users list. Run this one-time administrative statement with that verified UUID on the approved project to allow import only for that account. The update preserves other app metadata. Reauthenticate after setting it so the browser receives the new claim.

```sql
update auth.users
set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
  || jsonb_build_object('attendance_legacy_owner', true)
where id = '00000000-0000-0000-0000-000000000000'::uuid
returning id;
```

Replace the placeholder with the verified UUID and confirm the update returns one row. Use this flag only for the original owner. New signup profiles cannot assign it. Upgrade at the existing URL and retain browser storage. Pending changes and local preferences import per device. Unmatched old marks appear in History as **Device only** for the original account to review.

## 4. Deploy after approval

1. Confirm the destination Supabase project and reviewed GitHub revision. Apply the SQL in order, verify history counts, and set the old-account flag if device data needs to transfer.
2. Set the production app URL and permitted redirect URL in Supabase. Enable email confirmation and configure custom SMTP before inviting students. Supabase's default mail service is limited to team addresses. Open public signups only after the staging separation and email tests pass. See [Supabase custom SMTP](https://supabase.com/docs/guides/auth/auth-smtp).
3. Deploy the reviewed site files to the existing GitHub Pages URL. Reopen existing browser and installed copies without clearing site data. Sign in to the original account first and check a few old marks, the selected odd semester, and synced totals.
4. Use a controlled second account to confirm a real email signup, profile save, empty dashboard, and isolated marks. Remove or disable the Telegram Edge Function only if it is dedicated to this tracker and that production cleanup has been approved.

## 5. Recover or roll back

Keep both migrations and all data available while resolving a frontend issue. A previously approved semester-aware frontend can be redeployed if it respects the current account boundary. If necessary, pause public signups and show a maintenance page. The single-semester build's Reset can delete all marks for the signed-in user, including new semesters, and that build still calls Telegram.

If a browser appears to have missing legacy data, check the original account and site URL, the account flag, and the **Device only** label in History. Preserve the private browser backups. If database recovery is required, restore to a separate project first and reconcile any marks recorded after the backup. Keep the original production database available until recovery is verified.
