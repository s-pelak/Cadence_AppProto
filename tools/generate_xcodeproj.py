#!/usr/bin/env python3
"""Generate Cadence.xcodeproj/project.pbxproj by hand.

No Xcode is available on this machine, so the project file is generated
from the file tree: every .swift file under Cadence/ and Shared/ goes into
the iOS target (Cadence, bundle id com.stefan.cadence); every .swift file
under CadenceWatch/ and Shared/ goes into the watchOS target
(CadenceWatch). The watch app is embedded in the iOS app.

Re-run this script after adding/removing source files. Signing (team)
must be set on first open in Xcode; there is no AppIcon asset and no
Archivo font files yet — both are noted in the README, not faked here.
"""
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if os.path.basename(ROOT) != "cadence-ios" and os.path.isdir(os.path.join(os.getcwd(), "Cadence")):
    ROOT = os.getcwd()

IOS_BUNDLE_ID = "com.stefan.cadence"
WATCH_BUNDLE_ID = "com.stefan.cadence.watchapp"


def pbx_id(seed: str) -> str:
    """Stable 24-hex-char PBX object id from a seed string."""
    return hashlib.sha256(seed.encode()).hexdigest()[:24].upper()


def collect(rel_dir: str) -> list:
    out = []
    base = os.path.join(ROOT, rel_dir)
    for dirpath, _dirs, files in os.walk(base):
        for name in sorted(files):
            if name.endswith(".swift"):
                out.append(os.path.relpath(os.path.join(dirpath, name), ROOT))
    return sorted(out)


def main() -> int:
    ios_files = collect("Cadence")
    watch_files = collect("CadenceWatch")
    shared_files = collect("Shared")
    entitlements = "Cadence/Cadence.entitlements"

    ids = {}
    def oid(kind: str, key: str) -> str:
        k = f"{kind}:{key}"
        if k not in ids:
            ids[k] = pbx_id(k)
        return ids[k]

    # Object ids used across sections (computed once, referenced later).
    project_id = oid("P", "project")
    main_group = oid("G", "main")
    cadence_group = oid("G", "Cadence")
    watch_group = oid("G", "CadenceWatch")
    shared_group = oid("G", "Shared")
    products_group = oid("G", "Products")
    ios_target = oid("T", "ios")
    watch_target = oid("T", "watch")
    ios_app_ref = oid("FR", "PRODUCT:Cadence")
    watch_app_ref = oid("FR", "PRODUCT:CadenceWatch")
    ios_sources = oid("S", "ios")
    watch_sources = oid("S", "watch")
    ios_fw = oid("FW", "ios")
    watch_fw = oid("FW", "watch")
    ios_resources = oid("R", "ios")
    watch_resources = oid("R", "watch")
    embed_phase = oid("CP", "embed-watch")
    embed_bf = oid("BF", "embed:watch")
    ios_dep = oid("D", "ios-watch")
    watch_proxy = oid("TP", "watch")

    L = []
    w = L.append
    w("// !$*UTF8*$!")
    w("{")
    w("\tarchiveVersion = 1;")
    w("\tclasses = {")
    w("\t};")
    w("\tobjectVersion = 56;")
    w("\tobjects = {")

    # --- PBXBuildFile (one section) ---
    w("/* Begin PBXBuildFile section */")
    ios_bfs = []
    watch_bfs = []
    for path in ios_files + shared_files:
        bid = oid("BF", "ios:" + path)
        fid = oid("FR", path)
        ios_bfs.append(bid)
        w(f"\t\t{bid} /* {os.path.basename(path)} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {os.path.basename(path)} */; }};")
    for path in watch_files + shared_files:
        bid = oid("BF", "watch:" + path)
        fid = oid("FR", path)
        watch_bfs.append(bid)
        w(f"\t\t{bid} /* {os.path.basename(path)} in Sources */ = {{isa = PBXBuildFile; fileRef = {fid} /* {os.path.basename(path)} */; }};")
    w(f"\t\t{embed_bf} /* CadenceWatch.app in Embed Watch Content */ = {{isa = PBXBuildFile; fileRef = {watch_app_ref} /* CadenceWatch.app */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};")
    w("/* End PBXBuildFile section */")

    # --- PBXCopyFilesBuildPhase ---
    w("/* Begin PBXCopyFilesBuildPhase section */")
    w(f"\t\t{embed_phase} /* Embed Watch Content */ = {{isa = PBXCopyFilesBuildPhase; buildActionMask = 2147483647; dstPath = \"\"; dstSubfolderSpec = 16; files = (\n\t\t\t{embed_bf} /* CadenceWatch.app in Embed Watch Content */,\n\t\t); name = \"Embed Watch Content\"; runOnlyForDeploymentPostprocessing = 0; }};")
    w("/* End PBXCopyFilesBuildPhase section */")

    # --- PBXFileReference ---
    w("/* Begin PBXFileReference section */")
    seen = set()
    for path in ios_files + shared_files + watch_files:
        if path in seen:
            continue
        seen.add(path)
        fid = oid("FR", path)
        w(f"\t\t{fid} /* {os.path.basename(path)} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {path}; sourceTree = \"<group>\"; }};")
    ent_fid = oid("FR", entitlements)
    w(f"\t\t{ent_fid} /* Cadence.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = {entitlements}; sourceTree = \"<group>\"; }};")
    w(f"\t\t{ios_app_ref} /* Cadence.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Cadence.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w(f"\t\t{watch_app_ref} /* CadenceWatch.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = CadenceWatch.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
    w("/* End PBXFileReference section */")

    # --- PBXFrameworksBuildPhase ---
    w("/* Begin PBXFrameworksBuildPhase section */")
    w(f"\t\t{ios_fw} /* Frameworks */ = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
    w(f"\t\t{watch_fw} /* Frameworks */ = {{isa = PBXFrameworksBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
    w("/* End PBXFrameworksBuildPhase section */")

    # --- PBXGroup ---
    def children(paths):
        return ", ".join(f"{oid('FR', p)} /* {os.path.basename(p)} */" for p in paths)
    w("/* Begin PBXGroup section */")
    w(f"\t\t{main_group} = {{isa = PBXGroup; children = ({cadence_group} /* Cadence */, {watch_group} /* CadenceWatch */, {shared_group} /* Shared */, {products_group} /* Products */); sourceTree = \"<group>\"; }};")
    w(f"\t\t{cadence_group} = {{isa = PBXGroup; children = ({children(ios_files + [entitlements])}); path = Cadence; sourceTree = \"<group>\"; }};")
    w(f"\t\t{watch_group} = {{isa = PBXGroup; children = ({children(watch_files)}); path = CadenceWatch; sourceTree = \"<group>\"; }};")
    w(f"\t\t{shared_group} = {{isa = PBXGroup; children = ({children(shared_files)}); path = Shared; sourceTree = \"<group>\"; }};")
    w(f"\t\t{products_group} = {{isa = PBXGroup; children = ({ios_app_ref} /* Cadence.app */, {watch_app_ref} /* CadenceWatch.app */); name = Products; sourceTree = \"<group>\"; }};")
    w("/* End PBXGroup section */")

    # --- PBXNativeTarget ---
    w("/* Begin PBXNativeTarget section */")
    w(f"\t\t{ios_target} /* Cadence */ = {{isa = PBXNativeTarget; buildConfigurationList = {oid('CL', 'ios')} /* Build configuration list for PBXNativeTarget \"Cadence\" */; buildPhases = ({ios_sources} /* Sources */, {ios_fw} /* Frameworks */, {ios_resources} /* Resources */, {embed_phase} /* Embed Watch Content */); buildRules = (); dependencies = ({ios_dep} /* PBXTargetDependency */); name = Cadence; productName = Cadence; productReference = {ios_app_ref} /* Cadence.app */; productType = \"com.apple.product-type.application\"; }};")
    w(f"\t\t{watch_target} /* CadenceWatch */ = {{isa = PBXNativeTarget; buildConfigurationList = {oid('CL', 'watch')} /* Build configuration list for PBXNativeTarget \"CadenceWatch\" */; buildPhases = ({watch_sources} /* Sources */, {watch_fw} /* Frameworks */, {watch_resources} /* Resources */); buildRules = (); dependencies = (); name = CadenceWatch; productName = CadenceWatch; productReference = {watch_app_ref} /* CadenceWatch.app */; productType = \"com.apple.product-type.application\"; }};")
    w("/* End PBXNativeTarget section */")

    # --- PBXProject ---
    w("/* Begin PBXProject section */")
    w(f"\t\t{project_id} /* Project object */ = {{isa = PBXProject; attributes = {{LastUpgradeCheck = 1600; TargetAttributes = {{{ios_target} = {{CreatedOnToolsVersion = 16.0; }}; {watch_target} = {{CreatedOnToolsVersion = 16.0; }}; }}; }}; buildConfigurationList = {oid('CL', 'project')} /* Build configuration list for PBXProject \"Cadence\" */; compatibilityVersion = \"Xcode 14.0\"; developmentRegion = en; hasScannedForEncodings = 0; knownRegions = (en); mainGroup = {main_group}; productRefGroup = {products_group} /* Products */; projectDirPath = \"\"; projectRoot = \"\"; targets = ({ios_target} /* Cadence */, {watch_target} /* CadenceWatch */); }};")
    w("/* End PBXProject section */")

    # --- PBXResourcesBuildPhase ---
    w("/* Begin PBXResourcesBuildPhase section */")
    w(f"\t\t{ios_resources} /* Resources */ = {{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
    w(f"\t\t{watch_resources} /* Resources */ = {{isa = PBXResourcesBuildPhase; buildActionMask = 2147483647; files = (); runOnlyForDeploymentPostprocessing = 0; }};")
    w("/* End PBXResourcesBuildPhase section */")

    # --- PBXSourcesBuildPhase ---
    w("/* Begin PBXSourcesBuildPhase section */")
    ios_list = ",\n\t\t\t".join(f"{bid} /* {os.path.basename(p)} in Sources */" for bid, p in zip(ios_bfs, ios_files + shared_files))
    watch_list = ",\n\t\t\t".join(f"{bid} /* {os.path.basename(p)} in Sources */" for bid, p in zip(watch_bfs, watch_files + shared_files))
    w(f"\t\t{ios_sources} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (\n\t\t\t{ios_list},\n\t\t); runOnlyForDeploymentPostprocessing = 0; }};")
    w(f"\t\t{watch_sources} /* Sources */ = {{isa = PBXSourcesBuildPhase; buildActionMask = 2147483647; files = (\n\t\t\t{watch_list},\n\t\t); runOnlyForDeploymentPostprocessing = 0; }};")
    w("/* End PBXSourcesBuildPhase section */")

    # --- PBXTargetDependency + PBXContainerItemProxy ---
    w("/* Begin PBXTargetDependency section */")
    w(f"\t\t{ios_dep} /* PBXTargetDependency */ = {{isa = PBXTargetDependency; target = {watch_target} /* CadenceWatch */; targetProxy = {watch_proxy} /* PBXContainerItemProxy */; }};")
    w("/* End PBXTargetDependency section */")
    w("/* Begin PBXContainerItemProxy section */")
    w(f"\t\t{watch_proxy} /* PBXContainerItemProxy */ = {{isa = PBXContainerItemProxy; containerPortal = {project_id} /* Project object */; proxyType = 1; remoteGlobalIDString = {watch_target}; remoteInfo = CadenceWatch; }};")
    w("/* End PBXContainerItemProxy section */")

    # --- XCBuildConfiguration (one section) ---
    health_share = '"Cadence reads sleep, heart rate, HRV, workouts, body mass and blood glucose from Apple Health to coach your training."'
    health_update = '"Cadence writes workouts to Apple Health."'
    project_settings = {
        "Debug": [
            ("ALWAYS_SEARCH_USER_PATHS", "NO"),
            ("CLANG_ANALYZER_NONNULL", "YES"),
            ("CLANG_CXX_LANGUAGE_STANDARD", '"gnu++20"'),
            ("CLANG_ENABLE_MODULES", "YES"),
            ("CLANG_ENABLE_OBJC_ARC", "YES"),
            ("COPY_PHASE_STRIP", "NO"),
            ("DEBUG_INFORMATION_FORMAT", "dwarf"),
            ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
            ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
            ("GCC_NO_COMMON_BLOCKS", "YES"),
            ("LOCALIZATION_PREFS_STRING", "en"),
            ("MTL_ENABLE_DEBUG_INFO", "INCLUDE_SOURCE"),
            ("MTL_FAST_MATH", "YES"),
            ("ONLY_ACTIVE_ARCH", "YES"),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_VERSION", "5.0"),
        ],
        "Release": [
            ("ALWAYS_SEARCH_USER_PATHS", "NO"),
            ("CLANG_ANALYZER_NONNULL", "YES"),
            ("CLANG_CXX_LANGUAGE_STANDARD", '"gnu++20"'),
            ("CLANG_ENABLE_MODULES", "YES"),
            ("CLANG_ENABLE_OBJC_ARC", "YES"),
            ("COPY_PHASE_STRIP", "NO"),
            ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"'),
            ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
            ("GCC_C_LANGUAGE_STANDARD", "gnu17"),
            ("GCC_NO_COMMON_BLOCKS", "YES"),
            ("LOCALIZATION_PREFS_STRING", "en"),
            ("MTL_FAST_MATH", "YES"),
            ("SDKROOT", "iphoneos"),
            ("SWIFT_COMPILATION_MODE", "wholemodule"),
            ("SWIFT_VERSION", "5.0"),
        ],
    }
    def ios_settings():
        return [
            ("ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS", "YES"),
            ("CODE_SIGN_ENTITLEMENTS", "Cadence/Cadence.entitlements"),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", "1"),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "YES"),
            ("INFOPLIST_KEY_BGTaskSchedulerPermittedIdentifiers", '"com.stefan.cadence.nightly-sync"'),
            ("INFOPLIST_KEY_NSHealthShareUsageDescription", health_share),
            ("INFOPLIST_KEY_NSHealthUpdateUsageDescription", health_update),
            ("INFOPLIST_KEY_UIBackgroundModes", '"fetch"'),
            ("INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone", '"UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight"'),
            ("IPHONEOS_DEPLOYMENT_TARGET", "17.0"),
            ("LD_RUNPATH_SEARCH_PATHS", '"$(inherited) @executable_path/Frameworks"'),
            ("MARKETING_VERSION", "1.0"),
            ("PRODUCT_BUNDLE_IDENTIFIER", IOS_BUNDLE_ID),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SWIFT_EMBED_LIBRARIES_WITH_INSTALL", "YES"),
            ("TARGETED_DEVICE_FAMILY", '"1,2"'),
        ]
    def watch_settings():
        return [
            ("ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS", "YES"),
            ("CODE_SIGN_STYLE", "Automatic"),
            ("CURRENT_PROJECT_VERSION", "1"),
            ("ENABLE_PREVIEWS", "YES"),
            ("GENERATE_INFOPLIST_FILE", "YES"),
            ("INFOPLIST_KEY_WKCompanionAppBundleIdentifier", IOS_BUNDLE_ID),
            ("MARKETING_VERSION", "1.0"),
            ("PRODUCT_BUNDLE_IDENTIFIER", WATCH_BUNDLE_ID),
            ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
            ("SDKROOT", "watchos"),
            ("SKIP_INSTALL", "NO"),
            ("TARGETED_DEVICE_FAMILY", '"4"'),
            ("WATCHOS_DEPLOYMENT_TARGET", "10.0"),
        ]
    all_configs = []
    for owner in ("project", "ios", "watch"):
        for name in ("Debug", "Release"):
            if owner == "project":
                settings = project_settings[name]
            elif owner == "ios":
                settings = ios_settings()
            else:
                settings = watch_settings()
            all_configs.append((owner, name, settings))
    w("/* Begin XCBuildConfiguration section */")
    for owner, name, settings in all_configs:
        cid = oid("C", f"{owner}:{name}")
        w(f"\t\t{cid} /* {name} */ = {{isa = XCBuildConfiguration; buildSettings = {{")
        for k, v in settings:
            w(f"\t\t\t\t{k} = {v};")
        w(f"\t\t\t}}; name = {name}; }};")
    w("/* End XCBuildConfiguration section */")

    # --- XCConfigurationList ---
    w("/* Begin XCConfigurationList section */")
    owners = (("project", "PBXProject \"Cadence\""), ("ios", "PBXNativeTarget \"Cadence\""), ("watch", "PBXNativeTarget \"CadenceWatch\""))
    for owner, label in owners:
        lid = oid("CL", owner)
        d = oid("C", f"{owner}:Debug")
        r = oid("C", f"{owner}:Release")
        w(f"\t\t{lid} /* Build configuration list for {label} */ = {{isa = XCConfigurationList; buildConfigurations = ({d} /* Debug */, {r} /* Release */); defaultConfigurationIsVisible = 0; defaultConfigurationName = Release; }};")
    w("/* End XCConfigurationList section */")

    w("\t};")
    w(f"\trootObject = {project_id} /* Project object */;")
    w("}")

    out_dir = os.path.join(ROOT, "Cadence.xcodeproj")
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "project.pbxproj"), "w") as f:
        f.write("\n".join(L) + "\n")
    print(f"Wrote {out_dir}/project.pbxproj")
    print(f"iOS target: {len(ios_files)} Cadence files + {len(shared_files)} Shared files")
    print(f"watchOS target: {len(watch_files)} CadenceWatch files + {len(shared_files)} Shared files")
    return 0


if __name__ == "__main__":
    sys.exit(main())
