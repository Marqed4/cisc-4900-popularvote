# CISC-4900-PopularVote

## Project Overview
PopularVote is a web application enabling anonymous question submission and real-time clustering. The platform allows session hosts to gather feedback from groups, automatically organize submissions by topic using AI, and respond to aggregated questions.

## Core Functionality
The application supports several key workflows:

- **Anonymous Participation**: Users submit questions without identification, no account required
- **Automated Organization**: AI (Google Gemini) groups similar submissions into clusters
- **Host Responses**: Session leaders and promoted curators answer clustered questions collectively
- **Real-time Engagement**: Participants upvote questions and view responses live over WebSockets
- **Session Expansion & RAG Suggestions**: Hosts can upload notes (PDF) to seed suggested answers and a chat flow
- **Three Privacy Levels**: Each session picks one when it starts.
  - **Normal**: the server can read questions, so the AI can cluster them and suggest answers.
  - **Encrypted**: end-to-end encrypted. Questions and clustering stay in the browser and the server only relays ciphertext.
  - **Hashed identity**: encrypted, plus each participant is a per-session hash, so people cannot be linked across sessions. The host shares a 6 character decryption code.
- **Session Export**: Results download as PDF summaries

## Screenshots
All screenshots are in dark mode.

### Starting and joining a session
<img src="documents/screenshots/01-landing.jpg" alt="Landing page" width="640">

The host picks a topic and one of three privacy levels (Classic, Private, or Anonymous).

<img src="documents/screenshots/02-start-session-privacy-levels.jpg" alt="Start a session with the three privacy levels" width="360">

The host dashboard shows the join code and a QR code.

<img src="documents/screenshots/03-host-dashboard.jpg" alt="Host dashboard with the session code and QR code" width="640">

Participants join with the code and submit questions without an account.

<img src="documents/screenshots/04-participant-join.jpg" alt="Participant joining with a code" width="640">

<img src="documents/screenshots/05-participant-submit.jpg" alt="Participant submitting a question" width="640">

The same screen on a phone, where most people join from the QR code.

<img src="documents/screenshots/07-participant-phone.jpg" alt="Participant view on a phone" width="220">

### Host view
Submissions appear live on the host dashboard.

<img src="documents/screenshots/06-host-live-feed.jpg" alt="Host live feed of submissions" width="640">

After the host closes submissions, similar questions are grouped into clusters. In a Classic session the server does this with Gemini.

<img src="documents/screenshots/08-clusters-normal.jpg" alt="Clusters in a Classic session" width="640">

The host can change the look and background, and ending the session shows a summary that can be downloaded.

<img src="documents/screenshots/13-background-picker.jpg" alt="Appearance and background picker" width="640">

<img src="documents/screenshots/14-session-summary.jpg" alt="Session summary after the session ends" width="640">

### Private and Anonymous sessions
In a Private session the questions are clustered in the host's browser, since the server only holds ciphertext.

<img src="documents/screenshots/11-clusters-encrypted.jpg" alt="Clusters in a Private session" width="640">

In an Anonymous session the host is shown a 6 character decryption code once. Participants type it to unlock the room.

<img src="documents/screenshots/09-hashed-identity-passcode.jpg" alt="Decryption code shown to the host" width="640">

<img src="documents/screenshots/10-hashed-identity-locked-room.jpg" alt="Locked room waiting for the decryption code" width="640">

<img src="documents/screenshots/12-clusters-hashed-identity.jpg" alt="Clusters in an Anonymous session" width="640">

## Technology Foundation
The repository is split into `src/frontend` and `src/backend`:

- **Frontend**: React 19 + Vite, `socket.io-client`, `@supabase/supabase-js`, QR-code session join (`html5-qrcode`/`qrcode`), PDF export (`jspdf`)
- **Backend**: Python/Flask with `Flask-SocketIO` (`eventlet`) for real-time events, `Flask-Limiter` for rate limiting, `google-genai` for clustering/chat intelligence, `pypdf` for host-notes extraction, served in production via `gunicorn`
- **Persistence**: PostgreSQL via Supabase, backing sessions, submissions, and clusters. The backend keeps an in-memory cache hydrated from and written through to the database, not the sole source of truth

![Supabase schema](documents/design_documents/diagrams/08-supabase-schema.png)

Schema script and notes: `documents/design_documents/PostgreSQL Schema.sql` and `PostgreSQL Schema.md`.

The backend was originally built on Node.js/Express and later ported to Python/Flask to consolidate on a single runtime for AI/PDF tooling and WebSockets. See `documents/design_documents/` for the full design history and decision log.

## Deployment Context
The frontend deploys as a static build on Render's free tier. The backend runs separately on Railway. Because both are free/low tiers, initial requests following idle periods may experience delays during service reactivation.

## Getting Started
1. Clone the repository.
2. Copy `src/backend/.env.example` to `src/backend/.env` and fill in Supabase and Gemini credentials.
3. Copy `src/frontend/.env.example` to `src/frontend/.env` and fill in Supabase and API URL values.
4. Install backend dependencies from `src/backend/requirements.txt` and frontend dependencies via `npm install` in `src/frontend`.
5. Run the backend (`app.py`) and frontend (`npm run dev`) dev servers.

### Running with Docker
A multi-stage `Dockerfile` builds the Vite frontend and serves it from the Flask backend in one container.

1. Fill in `src/backend/.env` as above.
2. Put `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` in a `.env` at the repo root. Compose passes them to the frontend build.
3. Run `docker compose up --build` and open `http://localhost:6967`.

Host port `6967` maps to container port `2167` because the CORS and Socket.IO allowlist in `src/backend/app.py` only permits `http://localhost:6967`. Keep the backend at one worker, since `SessionManager` holds session state in memory.

## Community
The project welcomes contributions and maintains a contribution guide. It is licensed under the GNU Affero General Public License v3 (see `LICENSE`). Other legal notices are under `documents/legal/` and `documents/licenses/`.
