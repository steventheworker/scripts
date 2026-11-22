mkdir -p sync-encrypted
gpg -d ~/sync/encrypted.tar.gz.gpg | tar xz -C ~/sync-encrypted

########################
##         ssh         #
########################
# expose to working copy ( /mnt/ssh )
cp -R ~/sync-encrypted/.ssh/. /mnt/ssh/

# extract into ish ~/.ssh
# copy all keys/.pub, config
   # exclude: authorized_keys, known_hosts
for f in /mnt/ssh/*; do
    base=$(basename "$f")
    # Skip current dir, parent dir, and excluded files
    echo "copying $f..."
    case "$base" in
        .|..|authorized_keys|known_hosts)
            continue
            ;;
    esac
    cp -f "$f" ~/.ssh
done

# Fix permissions (required by SSH)
chmod 700 ~/.ssh
chmod 600 ~/.ssh/*
chmod 644 ~/.ssh/*.pub 2>/dev/null || true
