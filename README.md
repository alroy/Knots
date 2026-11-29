# Knots — To-Do App

Knots is a task management app built with Next.js and Supabase. It features an Inbox that combines your own tasks with Monday.com action items, real-time sync across devices, Google sign-in with admin approval for new users, a backlog with snooze, goals tracking, and Monday.com integration for task ingestion.

**Live:** https://app.knots.bot/

## Why I built it

Knots explores a more structured approach to personal task management: combining a fast daily task list, a backlog, goals, and external task ingestion into one workflow. The project focuses on practical product decisions such as reducing task capture friction, supporting real-time updates across devices, and keeping personal productivity data isolated per user.

## Tech Stack

- **Framework:** Next.js 14 (App Router, TypeScript)
- **Database:** Supabase (PostgreSQL with Row Level Security)
- **Styling:** Tailwind CSS with custom oklch color palette
- **Deployment:** Vercel

## Prerequisites

- Node.js 18+
- A [Supabase](https://supabase.com) project
- An [Anthropic](https://console.anthropic.com) API key (for transcript parsing)
- (Optional) A [Monday.com](https://monday.com) account for task ingestion

## Installation

1. **Clone the repository:**

   ```bash
   git clone https://github.com/alroy/Knots.git
   cd Knots
   ```

2. **Install dependencies:**

   ```bash
   npm install
   ```

3. **Configure environment variables:**

   Copy the example file and fill in your Supabase credentials:

   ```bash
   cp .env.example .env.local
   ```

   Edit `.env.local` with your values:

   ```env
   NEXT_PUBLIC_SUPABASE_URL=https://your-project.supabase.co
   NEXT_PUBLIC_SUPABASE_ANON_KEY=your-anon-key
   SUPABASE_SERVICE_ROLE_KEY=your-service-role-key
   NEXT_PUBLIC_SITE_URL=http://localhost:3000
   ANTHROPIC_API_KEY=your-anthropic-api-key
   ```

   For Monday.com integration (optional):

   ```env
   MONDAY_API_KEY=your-shared-monday-api-key
   ADMIN_EMAIL=admin@example.com
   NEXT_PUBLIC_ADMIN_EMAIL=admin@example.com
   ```

4. **Set up the database** (see next section).

5. **Start the development server:**

   ```bash
   npm run dev
   ```

   Open http://localhost:3000 in your browser.

## Database Setup

The complete database schema is in [`supabase/schema.sql`](supabase/schema.sql). To set up a new Supabase project, paste the whole file into the [Supabase SQL Editor](https://supabase.com/dashboard/project/_/sql) and run it once. It creates all tables, indexes, triggers, Row Level Security policies and Realtime settings.

The sign-up trigger (`handle_new_user()`) approves the admin email and `@zencity.io` accounts automatically. All other new users wait for admin approval. Edit that function if you run your own instance.

The file is a snapshot of the production schema. When you change the production database, update `supabase/schema.sql` in the same pull request.

## Available Scripts

| Command | Description |
|---------|-------------|
| `npm run dev` | Start development server |
| `npm run build` | Create production build |
| `npm start` | Start production server |
| `npm run lint` | Run ESLint |
| `npm test` | Run tests (Vitest) |
| `npm run test:watch` | Run tests in watch mode |

## Deployment

The app auto-deploys to Vercel when changes are merged to the `main` branch. To deploy manually:

1. Push your branch to GitHub.
2. Create a PR targeting `main`.
3. Merge — Vercel picks up the change automatically.

## Project Structure

```
app/             → Next.js App Router pages and API routes
components/      → React components (UI, auth, settings)
contexts/        → React context providers
hooks/           → Custom React hooks
lib/             → Utilities, Supabase client, Monday.com sync
supabase/        → Database schema (schema.sql)
tests/           → Vitest test files
public/          → Static assets
```
