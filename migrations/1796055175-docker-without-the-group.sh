# shellcheck shell=bash
# scope: system
# Docker without the docker group, as new installs have it: `docker` asks for your
# password through sudo (/usr/local/bin/docker), and archelon-docker-sudoless switches
# the group on or off. Nobody is taken out of the group here; whoever's in it is told
# what that means, and how to leave.

has_cmd docker || [[ -x /usr/bin/docker ]] || exit 0
install_root_file system/usr/local/bin/docker /usr/local/bin/docker 755
install_root_file system/usr/local/bin/archelon-docker-sudoless /usr/local/bin/archelon-docker-sudoless 755
members=$(getent group docker | cut -d: -f4)
if [[ -n $members ]]; then
  warn "in the docker group (root without a password): ${members//,/, }. archelon-docker-sudoless off leaves it; docker then asks for your password"
fi
info "docker: asks for your password unless you're in the docker group (archelon-docker-sudoless)"
