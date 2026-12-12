#!/usr/bin/env python3

"""Generate the source-oriented MWNet SPDX 2.3 software bill of materials."""

from __future__ import annotations

import argparse
import datetime
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys


REPOSITORY = os.environ.get("MWNET_REPOSITORY", "https://github.com/dev-zetta/MWNet").rstrip("/")


def read_match(path: pathlib.Path, pattern: str, description: str) -> str:
    match = re.search(pattern, path.read_text(encoding="utf-8"))
    if match is None:
        raise RuntimeError(f"could not determine {description} from {path}")
    return match.group(1)


def git_revision(root: pathlib.Path) -> str:
    result = subprocess.run(
        ["git", "-C", str(root), "rev-parse", "HEAD"],
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def creation_time() -> str:
    source_date_epoch = os.environ.get("SOURCE_DATE_EPOCH")
    if source_date_epoch is not None:
        timestamp = datetime.datetime.fromtimestamp(
            int(source_date_epoch), tz=datetime.timezone.utc
        )
    else:
        timestamp = datetime.datetime.now(tz=datetime.timezone.utc)
    return timestamp.replace(microsecond=0).isoformat().replace("+00:00", "Z")


def package(
    spdx_id: str,
    name: str,
    version: str | None = None,
    download: str = "NOASSERTION",
    license_declared: str = "NOASSERTION",
    comment: str | None = None,
    purl: str | None = None,
) -> dict[str, object]:
    result: dict[str, object] = {
        "SPDXID": spdx_id,
        "name": name,
        "downloadLocation": download,
        "filesAnalyzed": False,
        "licenseConcluded": "NOASSERTION",
        "licenseDeclared": license_declared,
        "copyrightText": "NOASSERTION",
    }
    if version is not None:
        result["versionInfo"] = version
    if comment is not None:
        result["comment"] = comment
    if purl is not None:
        result["externalRefs"] = [
            {
                "referenceCategory": "PACKAGE-MANAGER",
                "referenceType": "purl",
                "referenceLocator": purl,
            }
        ]
    return result


def generate(root: pathlib.Path) -> dict[str, object]:
    mwnet_version = read_match(
        root / "components/openmw-mp/Version.hpp",
        r'#define\s+MWNET_VERSION\s+"([^"]+)"',
        "MWNet version",
    )
    openmw_version = ".".join(
        read_match(
            root / "CMakeLists.txt",
            rf"set\(OPENMW_VERSION_{part}\s+([0-9]+)\)",
            f"OpenMW {part.lower()} version",
        )
        for part in ("MAJOR", "MINOR", "RELEASE")
    )
    gns_revision = read_match(
        root / "cmake/MWNetDependencies.cmake",
        r"GIT_TAG\s+([0-9a-f]{40})",
        "GameNetworkingSockets revision",
    )
    revision = git_revision(root)

    packages = [
        package(
            "SPDXRef-Package-MWNet",
            "MWNet",
            mwnet_version,
            f"git+{REPOSITORY}.git@{revision}" if REPOSITORY else "NOASSERTION",
            "GPL-3.0-or-later",
            comment=(
                "License terms are recorded in LICENSE. The inherited TES3MP "
                "additional terms and platform redistribution obligations are "
                "tracked in RELEASE_GATES.md."
            ),
            purl=f"pkg:generic/mwnet@{mwnet_version}?vcs_revision={revision}",
        ),
        package(
            "SPDXRef-Package-OpenMW",
            "OpenMW",
            openmw_version,
            "https://gitlab.com/OpenMW/openmw",
            "GPL-3.0-or-later",
            purl=f"pkg:generic/openmw@{openmw_version}",
        ),
        package(
            "SPDXRef-Package-GameNetworkingSockets",
            "GameNetworkingSockets",
            gns_revision,
            f"git+https://github.com/ValveSoftware/GameNetworkingSockets.git@{gns_revision}",
            "BSD-3-Clause",
            purl=f"pkg:github/ValveSoftware/GameNetworkingSockets@{gns_revision}",
        ),
        package(
            "SPDXRef-Package-libsodium",
            "libsodium",
            ">=1.0.18",
            "https://github.com/jedisct1/libsodium",
            "ISC",
            purl="pkg:generic/libsodium@1.0.18",
        ),
    ]

    runtime_dependencies = (
        ("libcurl", ">=7.85", "https://curl.se/libcurl/", "curl"),
        ("Boost", ">=1.70", "https://www.boost.org/", "BSL-1.0"),
        ("SQLite3", ">=3.41.1", "https://sqlite.org/", "blessing"),
        ("OpenSSL", ">=3.0", "https://www.openssl.org/", "Apache-2.0"),
        ("Protobuf", ">=3.21", "https://protobuf.dev/", "BSD-3-Clause"),
        ("LuaJIT", "2.1", "https://luajit.org/", "MIT"),
        ("MyGUI", "3.4.3", "https://github.com/MyGUI/mygui", "MIT"),
        ("RecastNavigation", "03259f3287ff8330f0d66fcd98d022edddffaa97", "https://github.com/OpenMW/recastnavigation", "Zlib"),
        ("OpenSceneGraph", ">=3.6.5", "https://github.com/OpenMW/osg", "LGPL-2.1-only WITH WxWindows-exception-3.1"),
        ("SDL2", ">=2.24", "https://www.libsdl.org/", "Zlib"),
        ("FFmpeg", ">=4.4", "https://ffmpeg.org/", "LGPL-2.1-or-later"),
        ("OpenAL-Soft", ">=1.19", "https://openal-soft.org/", "LGPL-2.0-or-later"),
        ("Bullet", ">=3.17", "https://pybullet.org/", "Zlib"),
        ("Qt6", ">=6.2", "https://www.qt.io/", "LGPL-3.0-only"),
        ("ICU", ">=70.1", "https://icu.unicode.org/", "ICU"),
        ("yaml-cpp", "c2680200486572baf8221ba052ef50b58ecd816e", "https://github.com/jbeder/yaml-cpp", "MIT"),
    )
    for name, version, url, license_id in runtime_dependencies:
        packages.append(package(f"SPDXRef-Package-{name}", name, version, url, license_id,
                                comment="Compiled or linked runtime dependency; resolve exact binary package versions in release artifacts."))

    packages.append(package("SPDXRef-Package-Caddy", "Caddy", "2.10.2", "https://caddyserver.com/", "Apache-2.0",
                            comment="Optional external container reverse proxy for public discovery deployment; not linked into MWNet binaries."))

    for name, rel_path, license_id in (
        ("CoreScripts", "files/mwnet/core-scripts", "MIT"),
        ("dkjson", "files/mwnet/core-scripts/lib/lua/dkjson.lua", "MIT"),
        ("DejaVuFonts", "files/data/fonts", "Bitstream-Vera"),
        ("DemonicLettersFont", "files/data/fonts", "LicenseRef-DemonicLetters"),
        ("MysticCardsFont", "files/data/fonts", "OFL-1.1"),
    ):
        packages.append(package(f"SPDXRef-Bundled-{name}", name, None, "NOASSERTION", license_id,
                                comment=f"Bundled in repository under {rel_path}."))

    packages[0]["sourceInfo"] = f"Git revision: {revision}"

    relationships = [
        {
            "spdxElementId": "SPDXRef-DOCUMENT",
            "relationshipType": "DESCRIBES",
            "relatedSpdxElement": "SPDXRef-Package-MWNet",
        },
        {
            "spdxElementId": "SPDXRef-Package-MWNet",
            "relationshipType": "VARIANT_OF",
            "relatedSpdxElement": "SPDXRef-Package-OpenMW",
        },
    ]

    ignored_extern = {"GameNetworkingSockets", "libsodium", "breakpad", "sol_config", "fetched"}
    for dependency in ("GameNetworkingSockets", "libsodium", *(item[0] for item in runtime_dependencies)):
        relationships.append(
            {
                "spdxElementId": "SPDXRef-Package-MWNet",
                "relationshipType": "DEPENDS_ON",
                "relatedSpdxElement": f"SPDXRef-Package-{dependency}",
            }
        )
    for bundled_name in ("CoreScripts", "dkjson", "DejaVuFonts", "DemonicLettersFont", "MysticCardsFont"):
        relationships.append(
            {
                "spdxElementId": "SPDXRef-Package-MWNet",
                "relationshipType": "CONTAINS",
                "relatedSpdxElement": f"SPDXRef-Bundled-{bundled_name}",
            }
        )

    extern_root = root / "extern"
    for dependency_path in sorted(path for path in extern_root.iterdir() if path.is_dir()):
        if dependency_path.name in ignored_extern or not any(dependency_path.iterdir()):
            continue
        safe_name = re.sub(r"[^A-Za-z0-9.-]", "-", dependency_path.name)
        spdx_id = f"SPDXRef-Bundled-{safe_name}"
        packages.append(
            package(
                spdx_id,
                dependency_path.name,
                comment=(
                    f"Bundled source under extern/{dependency_path.name}; version and license "
                    "metadata require confirmation against third-party notices."
                ),
            )
        )
        relationships.append(
            {
                "spdxElementId": "SPDXRef-Package-MWNet",
                "relationshipType": "CONTAINS",
                "relatedSpdxElement": spdx_id,
            }
        )

    namespace_digest = hashlib.sha256(
        f"{revision}:{mwnet_version}".encode("utf-8")
    ).hexdigest()
    return {
        "spdxVersion": "SPDX-2.3",
        "dataLicense": "CC0-1.0",
        "SPDXID": "SPDXRef-DOCUMENT",
        "name": f"MWNet-{mwnet_version}-source",
        "documentNamespace": f"https://spdx.org/spdxdocs/mwnet-{namespace_digest}",
        "creationInfo": {
            "created": creation_time(),
            "creators": ["Tool: MWNet-CI-generate-spdx-sbom"],
            "comment": (
                "Source inventory for MWNet additions and bundled extern components. "
                "Release packaging must merge resolved platform and binary dependency metadata."
            ),
        },
        "packages": packages,
        "relationships": relationships,
    }


def validate(document: dict[str, object]) -> None:
    if document.get("spdxVersion") != "SPDX-2.3":
        raise RuntimeError("unexpected SPDX version")
    packages = document.get("packages")
    relationships = document.get("relationships")
    if not isinstance(packages, list) or not isinstance(relationships, list):
        raise RuntimeError("packages and relationships must be arrays")
    identifiers = {entry.get("SPDXID") for entry in packages if isinstance(entry, dict)}
    required = {
        "SPDXRef-Package-MWNet",
        "SPDXRef-Package-OpenMW",
        "SPDXRef-Package-GameNetworkingSockets",
        "SPDXRef-Package-libsodium",
    }
    if not required.issubset(identifiers):
        raise RuntimeError("required package is absent from the SBOM")
    if len(identifiers) != len(packages):
        raise RuntimeError("package SPDX identifiers are not unique")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--output", type=pathlib.Path, required=True, help="SPDX JSON output path"
    )
    parser.add_argument(
        "--root",
        type=pathlib.Path,
        default=pathlib.Path(__file__).resolve().parent.parent,
        help="MWNet source tree",
    )
    args = parser.parse_args()

    document = generate(args.root.resolve())
    validate(document)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(
        json.dumps(document, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    print(
        f"Wrote {args.output} with {len(document['packages'])} packages",
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
