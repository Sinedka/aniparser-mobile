"""Check the pinned distribution and exercise the real wrapper in two clean homes."""
import hashlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

wrapper = Path(__file__).resolve().parents[1] / 'android/gradle/wrapper'
props = (wrapper / 'gradle-wrapper.properties').read_text()
archive = Path(sys.argv[1]).resolve()
with archive.open('rb') as f:
    digest = hashlib.file_digest(f, 'sha256').hexdigest()
assert f'distributionSha256Sum={digest}' in props.splitlines()
url, = [line for line in props.splitlines() if line.startswith('distributionUrl=')]
assert url.endswith('/' + archive.name)
with tempfile.TemporaryDirectory() as temp:
    root = Path(temp)
    jar = root / 'gradle-wrapper.jar'
    shutil.copyfile(wrapper / jar.name, jar)
    local = props.replace(url, 'distributionUrl=' + archive.as_uri())
    for valid in (False, True):
        jar.with_suffix('.properties').write_text(local if valid else local.replace(digest, '0'*64))
        check = subprocess.run(['java', '-Dgradle.user.home='+str(root/str(valid)), '-cp', str(jar),
                                'org.gradle.wrapper.GradleWrapperMain', '--version'],
                               cwd=root, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        assert (check.returncode == 0) == valid, check.stdout
        if not valid:
            assert digest in check.stdout and '0'*64 in check.stdout, check.stdout
        print('PASS valid archive' if valid else 'PASS incorrect digest rejected')
