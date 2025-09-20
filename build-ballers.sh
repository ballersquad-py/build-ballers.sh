#!/bin/bash
# Ballers Distro - Fixed Build Script for ARM64 Ubuntu
# Run this on Ubuntu 24.04 Noble

set -e

echo "=== Building Ballers Distro - Ultra Lightweight Debian Bookworm ==="

# Fix Ubuntu Noble ARM64 repository issues first
echo "=== Fixing Ubuntu Noble ARM64 repository issues ==="
sudo sed -i 's/^deb \[arch=amd64,arm64\]/deb [arch=amd64]/' /etc/apt/sources.list.d/*.list 2>/dev/null || true
sudo sed -i 's/^deb-src \[arch=amd64,arm64\]/deb-src [arch=amd64]/' /etc/apt/sources.list.d/*.list 2>/dev/null || true

# Remove problematic ARM64 architecture if added
sudo dpkg --remove-architecture arm64 2>/dev/null || true

# Clean and update
sudo apt clean
sudo rm -rf /var/lib/apt/lists/*
sudo apt update

# Install required packages (force amd64 architecture)
sudo apt install -y live-build debootstrap xorriso squashfs-tools

# Create build directory
mkdir -p ~/ballers-distro
cd ~/ballers-distro

# Clean any previous build
sudo rm -rf .build auto config

# Initialize live-build configuration for amd64 target
lb config \
    --distribution bookworm \
    --debian-installer false \
    --archive-areas "main contrib non-free non-free-firmware" \
    --security true \
    --updates true \
    --binary-images iso-hybrid \
    --memtest none \
    --bootappend-live "boot=live components quiet splash" \
    --bootloader syslinux \
    --linux-flavours amd64 \
    --architectures amd64 \
    --system live \
    --cache true \
    --debootstrap-options "--variant=minbase" \
    --hdd-label "BALLERS" \
    --iso-application "Ballers Distro" \
    --iso-publisher "Ballers Team" \
    --iso-volume "Ballers Distro v1.0" \
    --mirror-bootstrap "http://deb.debian.org/debian/" \
    --mirror-chroot "http://deb.debian.org/debian/" \
    --mirror-chroot-security "http://security.debian.org/" \
    --mirror-binary "http://deb.debian.org/debian/" \
    --mirror-binary-security "http://security.debian.org/"

# Create package lists directory
mkdir -p config/package-lists

# Essential minimal packages only
cat > config/package-lists/essential.list.chroot << 'EOF'
# Minimal kernel and boot
linux-image-amd64
live-boot
systemd-sysv

# Absolute essentials
busybox-static
util-linux
bash
nano

# Network basics
network-manager

# Hardware support (minimal)
firmware-linux-free
EOF

# Ultra minimal GUI
cat > config/package-lists/gui.list.chroot << 'EOF'
# Minimal X11
xserver-xorg-core
xserver-xorg-input-libinput
xserver-xorg-video-fbdev
xinit

# Lightest possible WM and apps
jwm
pcmanfm
xterm

# One font package
fonts-dejavu-core
EOF

# Remove heavy packages
cat > config/package-lists/remove.list.chroot << 'EOF'
# Remove documentation
man-db
manpages
doc-debian
info

# Remove unnecessary
aptitude
tasksel
discover
laptop-detect
os-prober
installation-report
EOF

# Create includes directory
mkdir -p config/includes.chroot/etc/skel/.jwm
mkdir -p config/includes.chroot/etc/skel/.config
mkdir -p config/includes.chroot/usr/local/bin
mkdir -p config/includes.chroot/etc/systemd/system/getty@tty1.service.d

# JWM Configuration (ultra minimal)
cat > config/includes.chroot/etc/skel/.jwmrc << 'EOF'
<?xml version="1.0"?>
<JWM>
    <RootMenu onroot="12">
        <Program icon="terminal.png" label="Terminal">xterm</Program>
        <Program icon="folder.png" label="Files">pcmanfm</Program>
        <Separator/>
        <Restart label="Restart JWM" icon="restart.png"/>
        <Exit label="Exit" confirm="true" icon="exit.png"/>
    </RootMenu>
    
    <Group>
        <Class>Xterm</Class>
        <Option>vmax</Option>
    </Group>
    
    <TaskList maxwidth="256"/>
    
    <Tray x="0" y="-1" autohide="false">
        <TaskList maxwidth="256"/>
        <Dock/>
        <Clock format="%H:%M"><Button mask="123">exec:xclock</Button></Clock>
    </Tray>
    
    <Key key="Alt+Tab">nextstacked</Key>
    <Key mask="A" key="F4">close</Key>
    <Key mask="A" key="F1">root:1</Key>
    
    <StartupCommand>pcmanfm --desktop</StartupCommand>
    <StartupCommand>xsetroot -solid "#2E3440"</StartupCommand>
</JWM>
EOF

# Auto-start X11
cat > config/includes.chroot/etc/skel/.profile << 'EOF'
# Auto-start X11 on tty1
if [ -z "$DISPLAY" ] && [ "$XDG_VTNR" = 1 ]; then
    exec startx
fi
EOF

# X11 session
cat > config/includes.chroot/etc/skel/.xinitrc << 'EOF'
#!/bin/bash
exec jwm
EOF

# Auto-login user
cat > config/includes.chroot/etc/systemd/system/getty@tty1.service.d/autologin.conf << 'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin user --noclear %I $TERM
EOF

# System configuration hook
mkdir -p config/hooks/live
cat > config/hooks/live/system-config.hook.chroot << 'EOF'
#!/bin/bash

# Create user
useradd -m -s /bin/bash -G sudo user
echo "user:ballers" | chpasswd

# Configure locale
echo "en_US.UTF-8 UTF-8" > /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

# Set hostname
echo "ballers" > /etc/hostname

# Disable unnecessary services
systemctl disable systemd-timesyncd
systemctl disable systemd-resolved
systemctl enable NetworkManager

# Make script executable
chmod +x /etc/skel/.xinitrc

# Clean system
apt-get clean
apt-get autoremove -y --purge

# Remove logs and cache
rm -rf /var/log/*
rm -rf /var/cache/apt/*
rm -rf /tmp/*
EOF

chmod +x config/hooks/live/system-config.hook.chroot

# Create custom bootloader splash
mkdir -p config/bootloaders/syslinux
cat > config/bootloaders/syslinux/splash.cfg << 'EOF'
default live
timeout 30

menu title Ballers Distro - Ultra Lightweight Linux

label live
menu label ^Boot Ballers Distro
kernel /live/vmlinuz
append initrd=/live/initrd boot=live components quiet splash

label live-safe
menu label Boot Ballers Distro (^Safe Mode)
kernel /live/vmlinuz
append initrd=/live/initrd boot=live components memtest noapic noapm nodma nomce nolapic nomodeset nosmp nosplash vga=normal

menu separator

label hdt
menu label ^Hardware Detection Tool
kernel hdt.c32
EOF

# Build the ISO
echo "=== Starting build process... This will take 10-30 minutes ==="
sudo lb build

# Rename the final ISO
if [ -f live-image-amd64.hybrid.iso ]; then
    mv live-image-amd64.hybrid.iso ballers-distro-v1.0.iso
    echo "=== Build Complete! ==="
    echo "ISO created: ballers-distro-v1.0.iso"
    echo "Size: $(du -h ballers-distro-v1.0.iso | cut -f1)"
    echo ""
    echo "Test with: qemu-system-x86_64 -cdrom ballers-distro-v1.0.iso -m 512M"
    echo "Burn to USB: sudo dd if=ballers-distro-v1.0.iso of=/dev/sdX bs=4M status=progress"
else
    echo "=== Build failed! Check the logs above ==="
fi

# Optional: Clean build files to save space
read -p "Clean build files? (y/N): " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    sudo lb clean --purge
    echo "Build files cleaned"
fi
