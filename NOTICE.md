# Notices

## Project status

NetEaseMusicCloudMatch iOS is an independent, unofficial open-source project. It is not affiliated with, authorized by, endorsed by, or sponsored by NetEase Cloud Music or its operators.

The project name and documentation refer to NetEase Cloud Music only to identify the service with which the tool is designed to interoperate. NetEase, NetEase Cloud Music, 网易 and 网易云音乐, together with their logos and service content, are trademarks or other protected property of their respective owners. The project license grants no rights to those names, services, interfaces, music, artwork, metadata, or other third-party content.

## Implementation lineage

This repository is an independent native SwiftUI iOS port of the MIT-licensed Windows implementation [`LuckyJie3/NetEaseMusicCloudMatch`](https://github.com/LuckyJie3/NetEaseMusicCloudMatch). The upstream snapshot used as the porting baseline is recorded in [`Reference/UPSTREAM.txt`](Reference/UPSTREAM.txt).

The Windows upstream implementation was itself informed by the following MIT-licensed projects:

- The original Windows project [`wuhenge/NeteaseMusicCloudMatch`](https://github.com/wuhenge/NeteaseMusicCloudMatch), distributed with an MIT License carrying `Copyright (c) 2023 Healer`.
- The macOS reference implementation [`joeyee233/NetEaseMusicCloudMatch`](https://github.com/joeyee233/NetEaseMusicCloudMatch), distributed with an MIT License carrying `Copyright (c) 2025 zhioak`.

The upstream copyright notices are retained in this repository's [LICENSE](LICENSE). Attribution does not imply that the referenced authors maintain, endorse, or are responsible for this iOS rewrite.

The app icon is derived from artwork in the MIT-licensed upstream repository. Third-party names, service content and trademarks remain the property of their respective owners.

## Protocol behavior and upstream research

The iOS port preserves the endpoints, query/form parameters, response field mappings, public error classifications, read retry rules, write no-retry rule and diagnostic redaction behavior of the Windows upstream. The upstream project documented its API observations in `docs/API.md` and `docs/RESEARCH.md`; those files are not redistributed here.

Upstream documentation records that Account, Cloud List, Cloud by ID and Song detail reads were confirmed with a real account, while successful Match/Cancel writes were still marked as pending manual real-account validation as of 2026-09-15. This iOS repository does not add an independent real-account verification claim for write operations.

## Direct dependencies of this iOS port

The iOS app uses only Apple system frameworks, including SwiftUI, Foundation, Combine, Security and URLSession. It does not link third-party runtime packages.

The original Windows upstream used the following packages, whose own licenses and copyright notices continue to apply to those projects. They are not bundled in this iOS repository:

| Package | Version | License |
| --- | ---: | --- |
| CommunityToolkit.Mvvm | 8.4.2 | MIT |
| Microsoft.Extensions.Hosting | 10.0.12 | MIT |
| Serilog | 4.4.0 | Apache-2.0 |
| Serilog.Extensions.Hosting | 10.0.0 | Apache-2.0 |
| Serilog.Sinks.File | 7.0.0 | Apache-2.0 |
| WPF-UI | 4.3.0 | MIT |
