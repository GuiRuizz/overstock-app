# overstock-app

Overstock app for the warehouse: order picking with item locations in 3D, and stock counts.

Part of Overstock, with `overstock-api`, `overstock-web` and `overstock-app`. Changes reach `main` through pull requests.

## Install on a phone

Needs Android 8 or later, 64-bit. Every CI run keeps the installer as the artifact `overstock-apk`. Each one is signed with a temporary key, so remove the old app before you install a new one.

The installer from CI uses the address in `.env.example`, the public demo server.

## Develop

Needs Flutter 3.50.1. Copy `.env.example` to `.env` first, then use `flutter run`. Git ignores `.env`, and the build fails without it.

`API_URL` in `.env` is the address of the server, without `/api`. For a server on your computer, use `http://localhost:8190` and link the phone with `adb reverse tcp:8190 tcp:8190`. Always use `https` for any other server. After you change `.env`, stop the app and start it again.

The file goes inside the installer, where anyone can read it. Never put a password or a key in it.

| Command | Does |
|---|---|
| `flutter test` | Tests, with a fake server in `test/` |
| `flutter analyze` | Static checks |
| `dart format lib test` | Formatting |
| `dart run swagger_parser` | Regenerates `lib/api/generated/` from the contract |

CI runs all of them, and builds the installer.

## API contract

`contract/openapi.yaml` is a copy of the contract in `overstock-api/docs/openapi.yaml`, **version 2.6.0**. Do not edit it here. To update it, copy the new version, run `dart run swagger_parser`, update the version in this file, and commit the result. `swagger_parser.yaml` lists the paths that the app uses.

## Saved access

After a sign-in with the password, the app can save the access behind the lock of the phone: fingerprint, PIN, pattern or password. The username and the password are encrypted with a key in the Android Keystore, and Android only uses it after the person passes the check. The session token only stays in memory.

- The app asks for the lock each time it opens, and when it comes back after 5 minutes away.
- Signing out keeps the saved access. "Remover este acesso do celular" on the sign-in page deletes it.
- It needs Android 11 or later and a lock on the phone. Without them, or without saving, the person types the password each time the app opens.
- Anyone who can unlock the phone can use the saved access, so do not save it on a phone whose PIN is shared.

## Barcodes

A count can find products with the camera, through `mobile_scanner`. The codes are read on the phone, without a connection, by the ML Kit library that is part of the app. The camera permission is only asked for when the reader opens. Without it, search by name, SKU or code still works.

## Features by company

The superadmin turns orders, counts and barcode reading on and off in the app for each company. The app shows what `GET /me` says is on, and asks again when it comes back to the front or the server refuses a feature.

## Lists

Orders, earlier counts and products not found load one page at a time, when the person gets close to the end. `PagedController` in `lib/api/paged.dart` holds what was loaded, and `LoadMore` in `lib/loading.dart` asks for the next page. When a list loads again, it brings back up to 200 items, so it does not jump to the top.

## 3D view

`assets/viewer/viewer.html` is built by `overstock-web` from the same code as its own 3D view. Do not edit it here. To update it, take `index.html` from the artifact `app-viewer` of a CI run in `overstock-web`, save it with that name, and run `sha256sum assets/viewer/viewer.html > assets/viewer/viewer.sha256`.

The page has no network access and never receives the session token. If it cannot open, the list still says where each item is.
