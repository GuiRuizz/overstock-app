# overstock-app

Overstock app for the warehouse: order picking with item locations in 3D, and stock counts.

Part of Overstock, with `overstock-api`, `overstock-web` and `overstock-app`. Changes reach `main` through pull requests.

## Install on a phone

Needs Android 8 or later, 64-bit. Every CI run keeps the installer as the artifact `overstock-apk`. Each one is signed with a temporary key, so remove the old app before you install a new one.

The address of the server is part of the app: `flutter build apk --dart-define=API_URL=https://...`. Without it, the app uses `http://localhost:8190`, for a phone linked to a computer with `adb reverse tcp:8190 tcp:8190`. There is no public server yet, so CI builds that one. Always use `https` for a real server.

## Develop

Needs Flutter 3.50.1.

| Command | Does |
|---|---|
| `flutter test` | Tests, with a fake server in `test/` |
| `flutter analyze` | Static checks |
| `dart format lib test` | Formatting |
| `dart run swagger_parser` | Regenerates `lib/api/generated/` from the contract |

CI runs all of them, and builds the installer.

## API contract

`contract/openapi.yaml` is a copy of the contract in `overstock-api/docs/openapi.yaml`, **version 2.6.0**. Do not edit it here. To update it, copy the new version, run `dart run swagger_parser`, update the version in this file, and commit the result. `swagger_parser.yaml` lists the paths that the app uses.

## Barcodes

A count can find products with the camera, through `mobile_scanner`. The codes are read on the phone, without a connection, by the ML Kit library that is part of the app. The camera permission is only asked for when the reader opens. Without it, search by name, SKU or code still works.

## Features by company

The superadmin turns orders, counts and barcode reading on and off in the app for each company. The app shows what `GET /me` says is on, and asks again when it comes back to the front or the server refuses a feature.

## 3D view

`assets/viewer/viewer.html` is built by `overstock-web` from the same code as its own 3D view. Do not edit it here. To update it, take `index.html` from the artifact `app-viewer` of a CI run in `overstock-web`, save it with that name, and run `sha256sum assets/viewer/viewer.html > assets/viewer/viewer.sha256`.

The page has no network access and never receives the session token. If it cannot open, the list still says where each item is.
