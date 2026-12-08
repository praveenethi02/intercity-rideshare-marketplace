-- What the user picked at sign-up, so the app opens on the passenger or the driver side.
-- The role stays PASSENGER until the driver form is sent (POST /drivers), as before.
ALTER TABLE users
  ADD COLUMN wants_to_drive BOOLEAN NOT NULL DEFAULT false;
