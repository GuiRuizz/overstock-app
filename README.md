# overstock-app

Overstock picking app: orders and item locations in 3D.

Part of Overstock, with `overstock-api`, `overstock-web` and `overstock-app`. Changes reach `main` through pull requests.

## Install on a phone

Needs Android 8 or later, 64-bit. Every CI run keeps the installer as the artifact `overstock-apk`. Each one is signed with a temporary key, so remove the old app before you install a new one.

At sign-in, the app asks for the address of the server. It accepts `http` only on the local network, such as `192.168.0.10:8090`. Any other address needs `https`.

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

`contract/openapi.yaml` is a copy of the contract in `overstock-api/docs/openapi.yaml`, **version 2.2.0**. Do not edit it here. To update it, copy the new version, run `dart run swagger_parser`, update the version in this file, and commit the result. `swagger_parser.yaml` lists the paths that the app uses.

## 3D view

`assets/viewer/viewer.html` is built by `overstock-web` from the same code as its own 3D view. Do not edit it here. To update it, take `index.html` from the artifact `app-viewer` of a CI run in `overstock-web`, save it with that name, and run `sha256sum assets/viewer/viewer.html > assets/viewer/viewer.sha256`.

The page has no network access and never receives the session token. If it cannot open, the list still says where each item is.
