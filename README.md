# Campus Navigator

Helps students and visitors find campus locations such as lecture rooms, examination halls, teachers' offices and labs, then guides them there on a map.

Built with Flutter, Riverpod, Supabase, OpenStreetMap (flutter_map) and the Groq API.

## Features

**Admin**
- Create, rename and delete sections (with confirmation)
- Add, edit and delete locations: name, section, building, floor, room, description and coordinates (pick on map or use GPS)
- Record routes by tapping waypoints on the map or adding GPS points

**User / Visitor**
- Sign in with email or Google, or continue as a guest
- Browse sections and the locations inside them
- Search by name, plus AI search that understands English and Roman Urdu ("mujhe computer lab jana hai")
- Location details and map-based navigation with distance, walking time and step-by-step directions
- Start from current GPS location, the Main Gate, another location or a point on the map
- Camera guide: camera view with a directional arrow (GPS + compass)
- AI assistant chat, voice commands, and AI route explanation
- Notifications for navigation start, arrival and newly added locations

## Data flow

```
Login / Signup / Google  ->  role check (profiles table)
        |                         |
      ADMIN                     USER
  sections, locations,    browse, search, details,
  routes                  AI assistant, navigation
        \                       /
              SUPABASE DATABASE
```

## Project structure

```
lib/
  main.dart                 startup: .env, Supabase, notifications
  store.dart                campus data (Riverpod notifier, Supabase or demo data)
  auth.dart                 login, signup, Google, roles
  assistant.dart            AI chat, AI search, route explanation (Riverpod)
  groq.dart                 Groq API client
  notification_service.dart local notifications
  mic_button.dart           speech-to-text
  widgets.dart              shared widgets, map helpers, direction steps
  screens/
    auth_screen.dart        sign-in screen and role-based routing
    admin/                  admin dashboard, location form, route editor
    user/                   home, details, navigation, camera guide, assistant
supabase/
  migrations/               database schema (tables, roles, security policies)
  seed.sql                  sample campus: 5 sections, 10 locations, 10 routes
```

## Setup

1. Install packages:
   ```
   flutter pub get
   ```
2. Copy `.env.example` to `.env` and fill in:
   | Key | Where to find it |
   |---|---|
   | `SUPABASE_URL` | Supabase dashboard > Project Settings > API |
   | `SUPABASE_ANON_KEY` | Same page, the publishable key |
   | `GROQ_API_KEY` | https://console.groq.com/keys |
   | `GROQ_MODEL` | Optional. Defaults to `openai/gpt-oss-120b` |

   Leave the Supabase values blank to run in demo mode with sample data
   (admin `admin@campus.edu` / `admin123`, user `user@campus.edu` / `user123`).
3. Create the database (Supabase CLI):
   ```
   npx supabase login
   npx supabase link --project-ref <your-project-ref>
   npx supabase db push --include-seed
   ```
   Or paste `supabase/migrations/*.sql` and then `supabase/seed.sql` into the Supabase SQL editor.
4. Sign up in the app, then make your account admin in the SQL editor:
   ```sql
   update profiles set role = 'admin' where email = 'you@example.com';
   ```
5. Run:
   ```
   flutter run
   ```

## Notes

- `.env` is git-ignored. The Groq key is bundled into the app, which is fine for a demo but should move behind a server for production.
- Google sign-in needs the Google provider enabled in Supabase and the redirect URL `io.supabase.campusnavigator://login-callback/`.
- Sample coordinates are placeholders; re-pick locations and routes for your real campus in the admin screens.

