"""Select the pinned stable Xcode and require iOS 27 SDKs before building."""

from pathlib import Path
import os
import re
import subprocess
import sys


def select_toolchain(root, environment):
    version = (root / '.xcode-version').read_text().strip()
    if not re.fullmatch(r'27\.\d+(?:\.\d+)?', version):
        raise RuntimeError('.xcode-version must specify a stable Xcode 27 release.')
    developer = Path(f'/Applications/Xcode_{version}.app/Contents/Developer')
    if not developer.is_dir():
        raise RuntimeError(f'Pinned Xcode is not installed: {developer}')
    selected = dict(environment, DEVELOPER_DIR=str(developer))

    def output(*command):
        return subprocess.check_output(command, env=selected, text=True).strip()

    xcode = output('xcodebuild', '-version')
    if xcode.splitlines()[0] != f'Xcode {version}':
        raise RuntimeError(f'Expected Xcode {version}; found {xcode}')
    sdks = {}
    for sdk in ('iphoneos', 'iphonesimulator'):
        sdk_version = output('xcrun', '--sdk', sdk, '--show-sdk-version')
        if not re.fullmatch(r'27\.\d+(?:\.\d+)?', sdk_version):
            raise RuntimeError(f'{sdk} must use an iOS 27 SDK; found {sdk_version}')
        sdks[sdk] = sdk_version
    if sdks['iphoneos'] != sdks['iphonesimulator']:
        raise RuntimeError(f'Device and simulator SDK versions do not match: {sdks}')
    print(xcode)
    print(f'iOS device SDK: {sdks["iphoneos"]}')
    print(f'iOS simulator SDK: {sdks["iphonesimulator"]}')
    return {
        'DEVELOPER_DIR': str(developer),
        'IOS_SIMULATOR_SDK_VERSION': sdks['iphonesimulator'],
    }


def main():
    try:
        selection = select_toolchain(Path(__file__).resolve().parent.parent, os.environ)
        if os.environ.get('GITHUB_ENV'):
            with Path(os.environ['GITHUB_ENV']).open('a') as file:
                for name, value in selection.items():
                    file.write(f'{name}={value}\n')
        else:
            print(f'For subsequent local commands, export DEVELOPER_DIR="{selection["DEVELOPER_DIR"]}"')
    except (OSError, RuntimeError, subprocess.CalledProcessError) as error:
        print(f'Toolchain check failed: {error}', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
