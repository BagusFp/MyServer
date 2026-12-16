# Data safety declaration (draft)

ServerSaku does not require an account and does not collect data on developer-owned servers.

| Data | Collected / stored | Purpose | Shared |
|---|---|---|---|
| SSH host, port, username, password | On device only (secure local storage) | Connect to the VPS the user configures | No |
| Host-key fingerprints | On device only | Pin the SSH host key | No |
| Services, web apps, metrics, health history | On device only | Dashboard, alerts and widget | No |
| AI prompts and file attachments | Sent to the user's own server over the SSH tunnel to OpenCode | Generate answers | Only to the user's own VPS |
| Notification history | On device only | Show alert history | No |
| Exported configuration | Encrypted file chosen by the user (AES-256-GCM, PBKDF2) | Backup/restore | No |

- No advertising SDK, no analytics SDK, no crash-reporting SDK.
- No third-party account login.
- All network traffic goes directly from the device to the server address the user enters, plus a local `127.0.0.1` tunnel for OpenCode.
- App uses cleartext traffic for the local tunnel and user-configured web apps; declare this in the Play Console questionnaire.
- `android:allowBackup="false"` prevents credentials from leaving the device via cloud backup.

Adjust this declaration to match the final app behaviour before submitting.
