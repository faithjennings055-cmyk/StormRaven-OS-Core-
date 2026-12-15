#!/bin/bash
set -e

echo "🚀 Installing StormRaven Gold Standard DevBox Config..."

# 1. Create local bin directory
mkdir -p ~/bin
export PATH="$HOME/bin:$PATH"

# 2. Create a Python-based ssh-keygen fallback for environments without it
cat << 'EOF' > ~/bin/ssh-keygen
#!/usr/bin/env python3
import os
import sys
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519

def generate_key():
    try:
        private_key = ed25519.Ed25519PrivateKey.generate()
        # Private key
        with open(os.path.expanduser("~/.ssh/id_ed25519"), "wb") as f:
            f.write(private_key.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.PKCS8,
                encryption_algorithm=serialization.NoEncryption()
            ))
        # Public key
        public_key = private_key.public_key()
        pub_bytes = public_key.public_bytes(
            encoding=serialization.Encoding.OpenSSH,
            format=serialization.OpenSSHedPublicKeyFormat
        )
        with open(os.path.expanduser("~/.ssh/id_ed25519.pub"), "wb") as f:
            f.write(pub_bytes)
        print("✅ Generated Ed25519 key pair in ~/.ssh/")
    except Exception as e:
        print(f"❌ Error generating key: {e}")
        sys.exit(1)

if __name__ == "__main__":
    generate_key()
EOF
chmod +x ~/bin/ssh-keygen

# 3. Configure SSH for low-latency / anti-drop on iOS
mkdir -p ~/.ssh
chmod 700 ~/.ssh

cat << 'EOF' > ~/.ssh/config
Host *
    ServerAliveInterval 15
    ServerAliveCountMax 6
    ControlMaster auto
    ControlPath ~/.ssh/sockets/%H-%r
    ControlPersist 10m
    Compression yes
    IdentityFile ~/.ssh/id_ed25519
EOF
mkdir -p ~/.ssh/sockets
chmod 600 ~/.ssh/config

# 4. Update shell profile for PATH
PROFILE_FILE="$HOME/.profile"
[ -f "$HOME/.bashrc" ] && PROFILE_FILE="$HOME/.bashrc"
[ -f "$HOME/.zshrc" ] && PROFILE_FILE="$HOME/.zshrc"

if ! grep -q "HOME/bin" "$PROFILE_FILE"; then
    echo 'export PATH="$HOME/bin:$PATH"' >> "$PROFILE_FILE"
fi

# 5. Drop a basic main.py for the Web OS preview
mkdir -p ~/stormraven
cat << 'EOF' > ~/stormraven/main.py
from http.server import HTTPServer, BaseHTTPRequestHandler

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header('Content-type', 'text/html')
        self.end_headers()
        self.wfile.write(b"<h1>ALFHEIMR - Star Forge Web OS</h1><p>DevBox Preview Active</p>")

print("Sovereign Web OS Preview running on port 8080...")
server = HTTPServer(('0.0.0.0', 8080), Handler)
server.serve_forever()
EOF

echo "✅ DevBox Gold Standard setup complete!"
echo "👉 Run 'python3 ~/stormraven/main.py' to start the preview on :8080"

echo ""
echo "🧪 Running final validation..."
if [ -f ~/bin/ssh-keygen ]; then echo "  - ssh-keygen fallback: OK"; else echo "  - ssh-keygen fallback: MISSING"; fi
if [ -f ~/.ssh/config ]; then echo "  - ssh config: OK"; else echo "  - ssh config: MISSING"; fi
if [ -f ~/stormraven/main.py ]; then echo "  - web os preview: OK"; else echo "  - web os preview: MISSING"; fi
echo "Validation complete."
