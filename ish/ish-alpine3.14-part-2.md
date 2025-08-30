shell-gpt
python3 -m pip install shell-gpt
error: python3 -m pip install shell-gpt

sync ssh keys
install:
on mac:
brew install gnupg
on ish:
apk add gnupg

-   clone scripts repo \* clone inside scripts folder —make one if DNE in working directory
    ln -s /mnt/WC/scripts ~/scripts
    chmod +x ~/scripts/ish/use-macos-share.sh
-   we expose ssh keys here (since hidden folders don't show in files... (so we can pick keys in working copy/termius))
    mkdir /mnt/ssh && mount -t ios x /mnt/ssh
    usage:
    on mac:
    ~/scripts/ish/share-macos.sh
-   [Enter passphrase (Passwords.app)]
    on ish:
    ~/scripts/ish/use-macos-share.sh
-   [Enter passphrase (Passwords.app)]
