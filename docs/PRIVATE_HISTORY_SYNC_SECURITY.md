# Private history sync and security design

## Product decision

MarketPilot AI is a local-first Windows and Android application. It does not depend on the user's Ubuntu/NetSpeed server.

Market data is fetched directly by each installed client from the configured public market-data provider. Technical indicators and forecast calculations run on the device. Local history remains available when the device is offline.

Cross-device history sync is optional and private to the signed-in account. There is no shared history visible to every app user.

## Security model

1. **Account isolation:** Supabase Auth identifies the account. Every cloud row is owned by exactly one `auth.uid()`.
2. **End-to-end encryption:** History is encrypted in the client before upload. The cloud stores ciphertext, not readable history records.
3. **Key separation:** The vault passphrase is separate from the account password. A per-account salt is stored in a row protected by RLS. The client derives a 256-bit AES key with PBKDF2-HMAC-SHA256 (250,000 iterations).
4. **Local protection:** The derived key and Supabase auth session are stored only in the operating system's secure credential store. History files are encrypted with AES-256-GCM. Guest history and each signed-in account use separate local files and separate local encryption keys.
5. **Transport protection:** Supabase connections use HTTPS/TLS.
6. **Least privilege:** The app uses only the Supabase publishable/anon key. No service-role key, exchange secret, or provider secret is embedded in the Windows or Android app.
7. **No server dependency:** No request is sent to the user's Ubuntu/NetSpeed server for app operation.

## Recovery warning

The vault passphrase is required to decrypt synced history on a new device. It must never be sent to Supabase. If it is lost and no recovery copy exists, encrypted history cannot be recovered by the service provider. The app must clearly explain this before enabling sync and offer a recovery-code export.

## Supabase setup

Create a Supabase project, then run `supabase/private_history_schema.sql` in the SQL editor. Configure the client at build time:

- `SUPABASE_URL` — project URL
- `SUPABASE_ANON_KEY` — publishable/anon key

These are public client configuration values, not service-role secrets. Database security depends on the included RLS policies and client-side encryption. Never add a service-role key to this repository.

Build example:

```bash
flutter build windows --release \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_PUBLISHABLE_KEY
```

For Android, use the same `--dart-define` values with `flutter build apk --release`.

## Data lifecycle

- Public market prices and candles are not private account data.
- Forecast runs, user notes, watchlists, and settings are local by default.
- When the user enables sync, each history event is encrypted locally and uploaded as an opaque ciphertext record.
- A second device signs into the same account and enters the same vault passphrase to decrypt and merge that account's events.
- RLS prevents a different account from selecting, inserting, updating, or deleting those rows.
- Signing out does not expose history. Local encrypted history remains on the device unless the user explicitly clears it. Guest history is not silently copied into a newly signed-in account; this avoids accidental cross-account data disclosure.

## Supabase SQL schema

See `supabase/private_history_schema.sql` for the exact tables and policies. Verify RLS is enabled and test with two separate accounts before enabling production sync.

## Release gate

Do not call cross-device sync production-ready until:
- Auth sign-up, sign-in, sign-out, and session restore pass on Windows and Android.
- Two-device sync is tested with the same account.
- Cross-account reads and writes are denied by RLS tests.
- Wrong vault passphrases fail closed.
- Ciphertext tampering fails AES-GCM authentication.
- Recovery-code export/import is tested.
- No secrets are present in the repository, app bundle, logs, or crash reports.
