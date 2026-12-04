ish setup/install notes
apk update
apk upgrade

...we need to do neovim first since it uses different repositories... it will update all your packages with the wrong repos!!! we only need neovim from this...

neovim
https://github.com/DanielMSussman/neovim-iSH-iPad (older version)
echo https://dl-cdn.alpinelinux.org/alpine/v3.20/main >> /etc/apk/repositories
echo https://dl-cdn.alpinelinux.org/alpine/v3.20/community >> /etc/apk/repositories

# the above is temporary, /etc/apk/repositories resets

apk update
apk upgrade
apk add neovim
echo "alias vi='nvim'" >> ~/.zprofile
echo "alias vim='nvim'" >> ~/.zprofile
restart ish (remove temp repositories)

ssh
install openrc (service manager)
apk add openrc

vi /etc/inittab
replace ::sysinit:/sbin/openrc sysinit
with ::sysinit:/sbin/openrc

---

install openssh
passwd

apk add openssh
echo 'PermitRootLogin yes' >> /etc/ssh/sshd_config
mkdir ~/.ssh
touch ~/.ssh/config ~/.ssh/authorized_keys
rc-update add sshd #add service
methods to start ssh (rc-service recommended)

-   /usr/sbin/sshd
-   /etc/init.d/sshd start
    rc-service sshd start
-   sshd

(note: you CANNOT ssh into yourself on port 22, UNLESS you follow januszoles/ish on github (ish notes repo))

test login with password (must have passwd set or won't work):
ssh -v root@192.168.0.xxx # <--- add iphone to ~/.ssh/config

note: ssh-copy-id won't work without an existing key (or password login)
ssh-copy-id -i ~/.ssh/ish.pub iphone

ssh-agent
echo 'eval $(ssh-agent -s) > /dev/null 2>&1' >> ~/.zprofile
now, disable passwords:

echo 'PasswordAuthentication no' >> /etc/ssh/sshd_config
rc-service sshd update # if doesn't work, restart ish

NOTE: scp doesn't work w/o using -O option (prevents scp: Connection closed)

git
apk add git
git config --global color.ui auto
git config --global user.name ""
git config --global user.email ""

---

zsh + oh my zsh
apk add zsh
vi /etc/passwd
change root "ash" to "zsh"
https://ohmyz.sh /#install (copy & paste curl install command)
apk add curl
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"

---

python & yt-dlp & shell-gpt
apk add python3
echo "alias python='python3'" >> ~/.zprofile
echo "alias py='python'" >> ~/.zprofile
apk add --update-cache python3 py3-pip
python3 -m pip install --no-deps -U yt-dlp
python3 -m pip install shell-gpt

misc
apk add htop
apk add tmux
apk add imagemagick
apk add ffmpeg

DOESNT WORK
MYSQL, NGINX YARN TYPESCRIPT VITE

optional:
apk add nodejs npm

-   npm install -g yarn
    apk add g++

updating ish
cat /etc/alpine-release # check version
apk update
apk upgrade
mount working copy directories
Yes, you can mount anything visible in files. So the steps are:

1. Make sure your iOS apps data is visible in Files
2. (Inside iOS) make a directory where this should be visible mkdir -p /mnt/WC
3. mount -t ios x /mnt/WC The x is where normally mount is told where the file system to be mounted is located, since that parameter is ignored, it can be anything, it just remains to make the mount syntax consistent.
   This will open a Files dialog, select what you want to mount and hit “Done” Now it is treated just as any other file system inside iSH!…Mounts will be remembered across restarts of iSH, so no need to do the usual thing and put permanent mounts inside /etc/fstab

-   in working copy
    -   make a folder named ".zsh"
    -   clone steventheworker/shell-scripts
        -   put inside .zsh folder
-   in ish - mount working copy as shown above - symbolical links - ln -s /mnt/WC ~/proj - ln -s /mnt/WC/.zsh/shell-scripts/run.sh ~/run.sh
    ... when running mount -t ios x /mnt/WC it brings file picker on ios. you can choose the working copy directory (if you enable showing working copy in finder locations!!!)
    tldr; (icloud sync'd ish folder + local working copy (WC))
    mkdir -p /mnt/WC
    mkdir -p /mnt/ish-shared
    mount -t ios x /mnt/WC
    mount -t ios x /mnt/ish-shared
    ln -s /mnt/WC ~/proj
    ln -s /mnt/ish-shared ~/sync
    hack to keep shell session alive (ish)
    REINSTALL ISH on MacOS:
    delete folder /Users/super/Library/Group Containers/group.app.ish.iSH

ish setup/install notes (2)
