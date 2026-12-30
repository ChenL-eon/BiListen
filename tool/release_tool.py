#!/usr/bin/env python3
"""BiListen 发布流水线与本地共用的纯标准库校验工具（阶段 8）。

子命令：
  version               输出 pubspec.yaml 的 versionName（如 0.1.0）
  check-tag             校验 GITHUB_REF_NAME（形如 v0.1.0）与 pubspec.yaml version 一致
  setup-keystore        在 CI 中从环境变量解码正式密钥库并生成 android/key.properties
  cleanup-keystore      仅在 GitHub Actions 环境（GITHUB_ACTIONS=true）清理临时密钥文件（防误删本机配置）
  verify-apk            校验 APK 的 ABI 目录与零桌面原生库
  verify-apk-signing    用 build-tools 的 apksigner.jar 校验签名有效且证书指纹为正式证书
  verify-win-zip        校验 Windows 绿色 zip 内关键文件（含 bilisten_smtc.dll、bilisten_lyrics.dll）存在且非空
  make-sums             生成 SHA256SUMS.txt 并渲染 Release 说明正文
"""
from __future__ import annotations

import argparse
import base64
import hashlib
import os
import re
import shutil
import subprocess
import sys
import zipfile
from pathlib import Path

EXPECTED_CERT_SHA256 = 'bc17aba4bc1a236b8e597c0c0176fc3bc1fb7095c354045ed769aeb376ed0df8'
EXPECTED_CERT_SHA256_COLON = 'BC:17:AB:A4:BC:1A:23:6B:8E:59:7C:0C:01:76:FC:3B:C1:FB:70:95:C3:54:04:5E:D7:69:AE:B3:76:ED:0D:F8'
# 兼容不同 build-tools 版本 apksigner 输出格式：
#   旧版（如 36.0.0）：Signer #1 certificate SHA-256 digest: <hex>（#1 后为空格）
#   新版（如 37.0.0）：V2 Signer: certificate SHA-256 digest: <hex>（V2 Signer 后有冒号）
CERT_DIGEST_RE = r'(?:Signer #1\s+|V\d+\s+Signer:\s+)certificate SHA-256 digest:\s*([0-9a-fA-F]+)'


def read_version() -> tuple[str, str]:
    text = Path('pubspec.yaml').read_text(encoding='utf-8')
    m = re.search(r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)(?:\+([0-9]+))?\s*$', text, re.M)
    if not m:
        raise SystemExit('ERROR: pubspec.yaml 未找到合法 version: x.y.z+n 字段')
    return m.group(1), m.group(2) or ''


def norm_entry(name: str) -> str:
    return name.replace('\\', '/')


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def md5_file(p: Path) -> str:
    h = hashlib.md5()
    with p.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.hexdigest()


def find_apksigner_jar() -> Path:
    candidates = []
    for env_key in ('ANDROID_HOME', 'ANDROID_SDK_ROOT'):
        v = os.environ.get(env_key)
        if v:
            candidates.append(Path(v))
    local_appdata = os.environ.get('LOCALAPPDATA')
    if local_appdata:
        candidates.append(Path(local_appdata) / 'Android' / 'Sdk')
    candidates.append(Path.home() / 'Android' / 'Sdk')

    jars: list[Path] = []
    for sdk in candidates:
        bt = sdk / 'build-tools'
        if bt.is_dir():
            jars.extend(bt.glob('*/lib/apksigner.jar'))
    if not jars:
        raise SystemExit('ERROR: 未找到 Android SDK build-tools/lib/apksigner.jar（请确认 ANDROID_HOME 已设置）')

    def ver_key(p: Path):
        return [int(x) if x.isdigit() else 0 for x in p.parent.parent.name.split('.')]

    chosen = sorted(jars, key=ver_key)[-1]
    return chosen.resolve()


def find_java() -> str:
    java_home = os.environ.get('JAVA_HOME')
    if java_home:
        exe = Path(java_home) / 'bin' / ('java.exe' if os.name == 'nt' else 'java')
        if exe.exists():
            return str(exe)
    found = shutil.which('java')
    if not found:
        raise SystemExit('ERROR: 未找到 java 可执行文件（请确认 JDK 17 已配置）')
    return found


def cmd_version(_args: argparse.Namespace) -> None:
    ver, _ = read_version()
    print(ver)


def cmd_check_tag(_args: argparse.Namespace) -> None:
    ver, _ = read_version()
    ref_name = os.environ.get('GITHUB_REF_NAME', '')
    if not ref_name.startswith('v'):
        raise SystemExit(f'ERROR: 正式发布 tag 必须以 v 开头，当前为 {ref_name!r}')
    tag_ver = ref_name[1:]
    if tag_ver != ver:
        raise SystemExit(
            f'ERROR: tag 版本 ({tag_ver}) 与 pubspec.yaml versionName ({ver}) 不一致！'
            f'请先修改 pubspec.yaml version 为 {tag_ver}+N 并推送 main，再打 tag。'
        )
    print(f'TAG_VERSION_CHECK_OK tag={ref_name} pubspec_version={ver}')


def cmd_setup_keystore(_args: argparse.Namespace) -> None:
    required = [
        'ANDROID_KEYSTORE_BASE64',
        'ANDROID_KEYSTORE_PASSWORD',
        'ANDROID_KEY_ALIAS',
        'ANDROID_KEY_PASSWORD',
    ]
    vals = {k: os.environ.get(k, '') for k in required}
    missing = [k for k, v in vals.items() if not v.strip()]
    if missing:
        raise SystemExit(f'ERROR: 缺少正式签名环境变量/Secrets: {", ".join(missing)}（正式版拒绝回退 debug 签名）')
    for k in ('ANDROID_KEYSTORE_PASSWORD', 'ANDROID_KEY_ALIAS', 'ANDROID_KEY_PASSWORD'):
        if '\n' in vals[k] or '\r' in vals[k]:
            raise SystemExit(f'ERROR: {k} 含非法换行符')

    raw = base64.b64decode(vals['ANDROID_KEYSTORE_BASE64'], validate=True)
    android_dir = Path('android')
    android_dir.mkdir(parents=True, exist_ok=True)
    ks_path = (android_dir / 'biting-release.jks').resolve()
    ks_path.write_bytes(raw)

    props = {
        'storeFile': ks_path.as_posix(),
        'storePassword': vals['ANDROID_KEYSTORE_PASSWORD'],
        'keyAlias': vals['ANDROID_KEY_ALIAS'],
        'keyPassword': vals['ANDROID_KEY_PASSWORD'],
    }
    kp_path = android_dir / 'key.properties'
    with kp_path.open('w', encoding='utf-8', newline='\n') as f:
        for k, v in props.items():
            f.write(f'{k}={v}\n')
    print(f'KEYSTORE_SETUP_OK jks_bytes={len(raw)} keyAlias={vals["ANDROID_KEY_ALIAS"]} properties={kp_path.as_posix()}')


def cmd_cleanup_keystore(_args: argparse.Namespace) -> None:
    if os.environ.get('GITHUB_ACTIONS') != 'true':
        print('CLEANUP_SKIPPED（非 GitHub Actions 环境，保护本机 key.properties 不被误删）')
        return
    for rel in ('android/biting-release.jks', 'android/key.properties'):
        p = Path(rel)
        if p.exists():
            p.unlink()
            print(f'CLEANUP_REMOVED {rel}')


def cmd_verify_apk(args: argparse.Namespace) -> None:
    p = Path(args.path)
    if not p.is_file():
        raise SystemExit(f'ERROR: APK 不存在: {p}')
    with zipfile.ZipFile(p) as zf:
        names = [norm_entry(n) for n in zf.namelist()]
    abis = sorted({n.split('/')[1] for n in names if n.startswith('lib/') and n.count('/') >= 2})
    # 决定设备能否真正运行的是引擎与 Dart AOT 所在的 ABI（libflutter.so / libapp.so）。
    # 第三方 AAR（如 jni / datastore）自带的几十 KB 预编译 .so 可能出现在其他 ABI 目录下，不应据此误判包型。
    engine_abis = sorted({n.split('/')[1] for n in names if re.match(r'^lib/[^/]+/libflutter\.so$', n)})
    desktop_hits = [n for n in names if n.lower().endswith('.dll') or 'cnativeapi' in n.lower()]

    if not engine_abis:
        raise SystemExit(f'ERROR: {p.name} 缺少 lib/<abi>/libflutter.so（不是有效的可运行 APK）')
    missing_app_so = [abi for abi in engine_abis if f'lib/{abi}/libapp.so' not in names]
    if missing_app_so:
        raise SystemExit(f'ERROR: {p.name} 引擎 ABI 缺少对应 libapp.so: {missing_app_so}')
    if desktop_hits:
        raise SystemExit(f'ERROR: {p.name} 混入桌面原生库（违反平台隔离铁律）: {desktop_hits[:5]}')

    engine_set = set(engine_abis)
    if args.mode == 'arm64':
        if engine_set != {'arm64-v8a'}:
            raise SystemExit(f'ERROR: arm64 包引擎 ABI 集合异常: {engine_abis}（预期仅 arm64-v8a）')
    elif args.mode == 'universal':
        required_abis = {'arm64-v8a', 'armeabi-v7a'}
        if not required_abis.issubset(engine_set):
            raise SystemExit(f'ERROR: universal 包引擎 ABI 不足: {engine_abis}（至少需包含 {sorted(required_abis)}）')
    else:
        raise SystemExit(f'ERROR: 未知 --mode {args.mode}')

    print(
        f'APK_ABI_CHECK_OK file={p.name} mode={args.mode} engine_abis={engine_abis} '
        f'all_lib_dirs={abis} bytes={p.stat().st_size} desktop_dll_count=0'
    )


def cmd_verify_apk_signing(args: argparse.Namespace) -> None:
    jar = find_apksigner_jar()
    java = find_java()
    print(f'Using apksigner.jar: {jar}')
    for apk in args.apks:
        p = Path(apk)
        if not p.is_file():
            raise SystemExit(f'ERROR: APK 不存在: {p}')
        r = subprocess.run(
            [java, '-jar', str(jar), 'verify', '--print-certs', str(p.resolve())],
            capture_output=True,
            text=True,
            encoding='utf-8',
            errors='replace',
        )
        out = (r.stdout or '') + '\n' + (r.stderr or '')
        if r.returncode != 0:
            raise SystemExit(f'ERROR: {p.name} apksigner 验签失败:\n{out}')
        matches = re.findall(CERT_DIGEST_RE, out)
        if not matches:
            raise SystemExit(f'ERROR: {p.name} 未能解析出签名证书 SHA-256:\n{out}')
        digests = sorted({d.lower() for d in matches})
        if any(d != EXPECTED_CERT_SHA256 for d in digests):
            raise SystemExit(
                f'ERROR: {p.name} 证书指纹不匹配！实际={digests}，预期正式证书={EXPECTED_CERT_SHA256}'
            )
        print(f'APK_SIGNATURE_OK file={p.name} cert_sha256={digests[0]} (bc17aba4...)')


def _self_check_cert_regex() -> None:
    samples = [
        'Signer #1 certificate SHA-256 digest: ' + EXPECTED_CERT_SHA256,
        'V2 Signer: certificate SHA-256 digest: ' + EXPECTED_CERT_SHA256,
        'V3 Signer: certificate SHA-256 digest: ' + EXPECTED_CERT_SHA256.upper(),
        'V2 Signer: certificate DN: C=US, O=Android\nV2 Signer: certificate SHA-256 digest: ' + EXPECTED_CERT_SHA256,
    ]
    for s in samples:
        m = re.findall(CERT_DIGEST_RE, s)
        assert m and m[0].lower() == EXPECTED_CERT_SHA256, f'正则自测失败: {s}'


def verify_win_zip_entries(p: Path) -> None:
    required = [
        'bilisten.exe',
        'flutter_windows.dll',
        'libmpv-2.dll',
        'media_kit_libs_windows_audio_plugin.dll',
        'data/app.so',
        'cnativeapi.dll',
        'bilisten_smtc.dll',
        'bilisten_lyrics.dll',
        'data/flutter_assets/windows/runner/resources/app_icon.ico',
        'README.txt',
    ]
    with zipfile.ZipFile(p) as zf:
        raw_map = {norm_entry(n): n for n in zf.namelist()}
        for req in required:
            hit = raw_map.get(req)
            if not hit:
                raise SystemExit(f'ERROR: Windows zip 缺少关键文件 {req}: {p}')
            info = zf.getinfo(hit)
            if info.file_size <= 0:
                raise SystemExit(f'ERROR: Windows zip 文件大小为 0 {req}: {p}')


def cmd_verify_win_zip(args: argparse.Namespace) -> None:
    p = Path(args.zip)
    if not p.is_file():
        raise SystemExit(f'ERROR: zip 不存在: {p}')
    verify_win_zip_entries(p)
    print(
        f'WIN_ZIP_CHECK_OK file={p.name} bytes={p.stat().st_size} '
        f'md5={md5_file(p)} sha256={sha256_file(p)}'
    )


def cmd_make_sums(args: argparse.Namespace) -> None:
    dist = Path(args.dir)
    if not dist.is_dir():
        raise SystemExit(f'ERROR: 目录不存在: {dist}')
    apks = sorted(dist.glob('*.apk'), key=lambda x: x.name)
    zips = sorted(dist.glob('*.zip'), key=lambda x: x.name)
    if len(apks) != 2 or len(zips) != 1:
        raise SystemExit(
            f'ERROR: dist 产物数量不符（预期 2 个 APK + 1 个 zip），实际 apks={[p.name for p in apks]} zips={[p.name for p in zips]}'
        )
    names = {p.name for p in apks}
    expected_names = {
        'BiListen-' + args.version + '-android-arm64.apk',
        'BiListen-' + args.version + '-android-universal.apk',
    }
    if names != expected_names:
        raise SystemExit(f'ERROR: APK 文件名与版本不匹配: {sorted(names)} != {sorted(expected_names)}')
    expected_zip = f'BiListen-{args.version}-windows-x64.zip'
    if zips[0].name != expected_zip:
        raise SystemExit(f'ERROR: Windows zip 文件名不匹配: {zips[0].name} != {expected_zip}')

    files = sorted(apks + zips, key=lambda x: x.name)
    for p in files:
        verify_apks = p.suffix.lower() == '.apk'
        if not verify_apks:
            verify_win_zip_entries(p)

    sums_lines = []
    md_rows = []
    for p in files:
        sha = sha256_file(p)
        md5 = md5_file(p)
        size = p.stat().st_size
        size_mb = f'{size / (1024 * 1024):.2f} MB'
        sums_lines.append(f'{sha}  {p.name}')
        md_rows.append(f'| `{p.name}` | {size_mb} | `{md5}` | `{sha}` |')
        print(f'RELEASE_FILE_SUM file={p.name} bytes={size} md5={md5} sha256={sha}')

    sums_path = dist / 'SHA256SUMS.txt'
    sums_path.write_text('\n'.join(sums_lines) + '\n', encoding='utf-8', newline='\n')

    tag = os.environ.get('GITHUB_REF_NAME') or f'v{args.version}'
    template = Path(args.template).read_text(encoding='utf-8')
    note = (
        template.replace('{{VERSION}}', args.version)
        .replace('{{TAG}}', tag)
        .replace('{{CERT_SHA256_COLON}}', EXPECTED_CERT_SHA256_COLON)
        .replace('{{CERT_SHA256}}', EXPECTED_CERT_SHA256)
        .replace('{{HASH_TABLE}}', '\n'.join(md_rows))
    )
    if '{{' in note or '}}' in note:
        raise SystemExit('ERROR: Release 说明存在未替换的模板占位符')
    Path(args.note_out).parent.mkdir(parents=True, exist_ok=True)
    Path(args.note_out).write_text(note, encoding='utf-8', newline='\n')
    print(f'SHA256SUMS_AND_NOTE_OK sums={sums_path.as_posix()} note={args.note_out}')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='cmd', required=True)

    sub.add_parser('version')
    sub.add_parser('check-tag')
    sub.add_parser('setup-keystore')
    sub.add_parser('cleanup-keystore')

    p_apk = sub.add_parser('verify-apk')
    p_apk.add_argument('path')
    p_apk.add_argument('--mode', choices=['arm64', 'universal'], required=True)

    p_sign = sub.add_parser('verify-apk-signing')
    p_sign.add_argument('apks', nargs='+')

    p_win = sub.add_parser('verify-win-zip')
    p_win.add_argument('zip')

    p_sums = sub.add_parser('make-sums')
    p_sums.add_argument('--dir', required=True)
    p_sums.add_argument('--version', required=True)
    p_sums.add_argument('--template', default='tool/release_notes.md')
    p_sums.add_argument('--note-out', default='dist/release_body.md')

    args = parser.parse_args()
    dispatch = {
        'version': cmd_version,
        'check-tag': cmd_check_tag,
        'setup-keystore': cmd_setup_keystore,
        'cleanup-keystore': cmd_cleanup_keystore,
        'verify-apk': cmd_verify_apk,
        'verify-apk-signing': cmd_verify_apk_signing,
        'verify-win-zip': cmd_verify_win_zip,
        'make-sums': cmd_make_sums,
    }
    dispatch[args.cmd](args)


if __name__ == '__main__':
    main()
