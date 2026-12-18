#!/bin/bash

#
# Copyright (C) 2023 Nethesis S.r.l.
# SPDX-License-Identifier: GPL-3.0-or-later
#

# Terminate on error
set -e

# Prepare variables for later use
images=()
# The image will be pushed to GitHub container registry
repobase="${REPOBASE:-ghcr.io/nethserver}"
# Configure the image name
reponame="glpi"
# Node.js 25+ no longer ships Corepack, install it from npm
# renovate: datasource=npm packageName=corepack
corepack_version=0.37.0
glpi_image="docker.io/glpi/glpi:12.0.3"
mariadb_image="docker.io/mariadb:12.3.4"
# Package deployment plugin, shipped in the image so nodes without Internet can enable it
# renovate: datasource=github-releases packageName=glpi-project/glpi-inventory-plugin
glpiinventory_version=1.7.0

# Show the GLPI version in the About page: the module version does not tell it
metadata_file="ui/public/metadata.json"
metadata_backup=$(mktemp)
cleanup() {
    cp "${metadata_backup}" "${metadata_file}"
    rm -f "${metadata_backup}"
}
cp "${metadata_file}" "${metadata_backup}"
trap cleanup EXIT
jq --arg v "${glpi_image##*:}" \
   '.upstream_name |= gsub("version set automatically"; $v)' \
   "${metadata_file}" > "${metadata_file}.tmp" && mv "${metadata_file}.tmp" "${metadata_file}"

# Create a new empty container image
container=$(buildah from scratch)

# Reuse existing nodebuilder-glpi container, to speed up builds
if ! buildah containers --format "{{.ContainerName}}" | grep -q nodebuilder-glpi; then
    echo "Pulling NodeJS runtime..."
    buildah from --name nodebuilder-glpi -v "${PWD}:/usr/src:Z" docker.io/library/node:26.15.0-slim
    buildah run nodebuilder-glpi sh -c "npm install -g corepack@${corepack_version} && corepack enable"
fi

echo "Build static UI files with node..."
buildah run \
    --workingdir=/usr/src/ui \
    --env="NODE_OPTIONS=--openssl-legacy-provider" \
    nodebuilder-glpi \
    sh -c "yarn install && yarn build"

# Add imageroot directory to the container image
buildah add "${container}" imageroot /imageroot
# The enrollment commands download the scripts of the tag of a release, or of the commit of any
# other build: a branch moves and is deleted after the merge
if [ "${GITHUB_REF_TYPE:-}" = tag ]; then
    git_ref="${GITHUB_REF_NAME}"
else
    git_ref="${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || true)}"
fi
git_ref_file="$(mktemp)"
printf '%s\n' "${git_ref}" > "${git_ref_file}"
buildah add --chmod 0644 "${container}" "${git_ref_file}" /imageroot/pypkg/git-ref
# The ref exists only in the repository that built it: a fork must serve its own scripts
git_repo="${GITHUB_REPOSITORY:-$(git remote get-url origin 2>/dev/null | sed -E 's#^.*github\.com[:/]##; s#\.git$##' || true)}"
printf '%s\n' "${git_repo}" > "${git_ref_file}"
buildah add --chmod 0644 "${container}" "${git_ref_file}" /imageroot/pypkg/git-repo
rm -f "${git_ref_file}"
buildah add "${container}" \
    "https://github.com/glpi-project/glpi-inventory-plugin/releases/download/${glpiinventory_version}/glpi-glpiinventory-${glpiinventory_version}.tar.bz2" \
    "/imageroot/glpi/glpiinventory-${glpiinventory_version}.tar.bz2"
buildah add "${container}" ui/dist /ui

buildah config --entrypoint=/ \
    --label="org.nethserver.authorizations=traefik@node:routeadm cluster:accountconsumer" \
    --label="org.nethserver.tcp-ports-demand=1" \
    --label="org.nethserver.rootfull=0" \
    --label="org.nethserver.min-core=3.20.1" \
    --label="org.nethserver.images=${mariadb_image} ${glpi_image}" \
    --label="org.nethserver.volumes=glpi-data" \
    "${container}"
# Commit the image
buildah commit "${container}" "${repobase}/${reponame}"

# Append the image URL to the images array
images+=("${repobase}/${reponame}")

#
# NOTICE:
#
# It is possible to build and publish multiple images.
#
# 1. create another buildah container
# 2. add things to it and commit it
# 3. append the image url to the images array
#

#
# Setup CI when pushing to Github. 
# Warning! docker::// protocol expects lowercase letters (,,)
if [[ -n "${CI}" ]]; then
    # Set output value for Github Actions
    printf "images=%s\n" "${images[*],,}" >> "${GITHUB_OUTPUT}"
else
    # Just print info for manual push
    printf "Publish the images with:\n\n"
    for image in "${images[@],,}"; do printf "  buildah push %s docker://%s:%s\n" "${image}" "${image}" "${IMAGETAG:-latest}" ; done
    printf "\n"
fi
