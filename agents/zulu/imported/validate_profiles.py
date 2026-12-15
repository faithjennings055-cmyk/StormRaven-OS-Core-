import plistlib
import hashlib
import os

profiles_dir = '/home/user/.self/webserver/static'
profiles = [f for f in os.listdir(profiles_dir) if f.endswith('.mobileconfig')]

for p in profiles:
    path = os.path.join(profiles_dir, p)
    try:
        with open(path, 'rb') as f:
            plistlib.load(f)
        print(f"✅ {p}: Valid Plist")
    except Exception as e:
        print(f"❌ {p}: Invalid Plist - {e}")

# Check DevBox SHA
sh_path = os.path.join(profiles_dir, 'setup-devbox.sh')
sha_path = os.path.join(profiles_dir, 'setup-devbox.sh.sha256')
if os.path.exists(sh_path) and os.path.exists(sha_path):
    with open(sh_path, 'rb') as f:
        actual = hashlib.sha256(f.read()).hexdigest()
    with open(sha_path, 'r') as f:
        expected = f.read().split()[0]
    if actual == expected:
        print("✅ setup-devbox.sh: SHA-256 matches")
    else:
        print(f"❌ setup-devbox.sh: SHA-256 mismatch! (Actual: {actual}, Expected: {expected})")
