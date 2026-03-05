# Secure Exam Portal Backend (Django)

## Features
- Role-based authentication for `examination`, `academic_coordinator`, `invigilator`, `student`.
- Secure username/password login using Django password hashing.
- JWT-based auth (access + refresh tokens).
- Login throttling + temporary lockout after repeated failed attempts.
- Security-hardened Django settings (secure headers, strict password validators, HTTPS-ready flags).

## Quick Start
1. Create venv and install dependencies:
   - `python -m venv .venv`
   - `.venv\Scripts\activate`
   - `pip install -r requirements.txt`
2. Create `.env` from `.env.example` and update values.
3. Run migrations:
   - `python manage.py makemigrations`
   - `python manage.py migrate`
4. Create demo users:
   - `python manage.py seed_users`
5. Start backend:
   - `python manage.py runserver 127.0.0.1:8000`

## Auth API
- POST `/api/auth/login/`
  - Body: `{ "username": "exam1", "password": "SecurePass@1234" }`
  - Returns: JWT tokens + authenticated user role.
- GET `/api/auth/me/`
  - Requires `Authorization: Bearer <access_token>`
