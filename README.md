# LGU Civil Registry for Android

Flutter app for recording birth, marriage, and death events. Staff can submit and search their own records. Admins can review pending records, see a summary, and export a CSV report. The app uses the original LGU seal and a white, teal, and slate theme.

## Try the offline demo

Install the demo APK, then tap **Open as Staff** or **Open as Admin**. Staff submissions and Admin decisions are shared between the two demo roles on the same device. App storage persists across launches. Demo data stays on the device. Use fictional information because this mode is for classroom demonstrations.

To demo the workflow, submit a record as Staff. Select Birth, Marriage, or Death. Download the editable blank form, complete it with fictional details, and attach the DOCX or PDF before submitting. Sign out, sign in as Admin, review the record, then return to Staff and check its status. The Reports tab is available to Admin.

## Configure a shared Supabase project

1. Create a fresh Supabase project. Run the migrations in `supabase/migrations/` in filename order using the SQL Editor or a linked CLI project.
2. Create two confirmed users under Authentication → Users → Add user with private passwords, then assign roles with the example below. Replace the example emails with your actual demo account emails. Keep account creation under the project owner's control.
3. Copy `supabase/config.example.json` to `supabase/config.local.json`. Enter the project URL and publishable key from the project's Connect panel. Administrator and service-role keys belong on the server only.
4. Build with `flutter build apk --release --target-platform android-arm64 --dart-define-from-file=supabase/config.local.json`. This scaffold uses Flutter's debug signing configuration for classroom sideloading. Configure a dedicated release keystore for distribution.
5. Test one account of each role on separate devices. Verify that an enrolled Staff can only read their own records, an unassigned account sees no records, and an administrator can review a pending record exactly once.

```sql
insert into public.profiles (id, role)
select id, 'staff'::public.registry_role from auth.users where email = 'staff@example.com'
union all
select id, 'admin'::public.registry_role from auth.users where email = 'admin@example.com';
```

## Develop

Run `flutter pub get`, `flutter analyze`, and `flutter test`. Run `flutter build apk --debug` to rebuild the offline demo. Use pull-to-refresh or the toolbar refresh button to retrieve changes made on another device.

This build covers registry data entry, status review, filtering, and a CSV report. All record types require a completed DOCX or PDF (up to 5 MB). An existing Supabase project that already has the registry and documents migrations needs only 202612110002_registry_forms.sql for this APK. In-app staff administration, PDF/Excel exports, and backup/restore UI are outside this build. The migration covers the functional registry workflow with a new data model and fictional demo data. It does not import the original MySQL records.






