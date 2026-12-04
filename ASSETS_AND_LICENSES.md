# DeadlineSnap — Assets & Licenses Inventory

## 1. Bundled Visual & Font Assets
| Asset Path | License / Origin | Bundled in Public Builds? | Notes |
|---|---|---|---|
| `assets/fonts/SpaceGrotesk.ttf` | SIL Open Font License 1.1 (`assets/fonts/SpaceGrotesk-OFL.txt`) | Yes | Variable display font |
| `assets/fonts/Inter.ttf` | SIL Open Font License 1.1 (`assets/fonts/Inter-OFL.txt`) | Yes | Variable body font |
| `assets/placeholders/support_qr_placeholder.png` | Generated geometric PNG (1,337 bytes) | Yes | Neutral placeholder shown when `ENABLE_AUTHORIZED_DONATION_QRS=false` |
| `web/icons/Icon-*.png`, `web/favicon.png` | Flutter project scaffold icons | Yes (Web) | PWA manifest & Safari touch icons |

## 2. Private Starter Donation Assets (Excluded from Git & Public Builds)
| File | Size (bytes) | SHA-256 | Bundled? |
|---|---|---|---|
| `assets/donations/gcash_qr.webp` | 74,572 | `E6F2DF0C09882FC02AFE8524B6B7F67445D557B2891E607868EBB18DABE453FE` | **NO** |
| `assets/donations/gotyme_qr.png` | 128,748 | `CCB8411E393759154C3C8961E1284F5DF2139976234C250AC083AE739C6EE488` | **NO** |
| `assets/donations/maya_qr.webp` | 45,548 | `0407E562D67F887AFB93E47B3FE21E517A7F75C4EEABD72980F065DF69F45235` | **NO** |

## 3. Third-Party Package Licenses (Flutter / Dart & Website)
All runtime dependencies use permissive open-source licenses (MIT, BSD-2/3-Clause, Apache-2.0, Zlib):
- Flutter / Dart SDK, `material_ui`, `cupertino_ui`, `flutter_localizations` (BSD-3-Clause)
- `flutter_riverpod`, `go_router`, `intl`, `uuid`, `crypto`, `equatable`, `collection`, `http`, `path`, `path_provider`, `shared_preferences`, `url_launcher`, `connectivity_plus`, `package_info_plus`, `image_picker`, `file_picker`, `share_plus`, `fl_chart`, `csv`, `qr_flutter`, `mobile_scanner`, `local_auth`, `flutter_local_notifications`, `flutter_secure_storage`, `sqflite`, `sqflite_common_ffi`, `idb_shim`, `encrypt`, `supabase_flutter` (MIT / BSD-3-Clause / Apache-2.0)
- `image`, `pdf`, `printing` (Apache-2.0)
- `google_mlkit_text_recognition` (BSD-3-Clause; on-device Android/iOS ML Kit SDK)
- `speech_to_text`, `flutter_tts`, `timezone` (BSD / MIT)
- Website: `vite` (MIT), `typescript` (Apache-2.0)
- Optional local LLM catalog metadata only (not bundled): `Qwen2.5-0.5B/1.5B-Instruct` (Apache-2.0).

Run `flutter test` or tap **Profile > About > View Open-Source Licenses** inside the app to inspect complete Flutter license notices.
