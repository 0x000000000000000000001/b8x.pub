#!/bin/bash
#
# You may use:
# $DEBUG
# $FORCE
# $HEAD_COMMIT
# $OUTPUT_FILE
# $PREV_HEAD_COMMIT
# $LAST_PULL_COMMIT
# $SOURCE
# $SALT
#

target_dir=b8x
if [[ $SOURCE != "" ]]; then
    target_dir=b8x/$SOURCE
fi

dir=/var/www/$target_dir 
cd $dir

# >> NPM install
JS_DIR="run/bak/js"
npm_json_hash() {
    echo $(md5sum <(cat ./$JS_DIR/package-lock.json 2>&1) | cut -d' ' -f1)
}
npm_lock_hash() {
    echo $(md5sum <(cat ./$JS_DIR/package.json 2>&1) | cut -d' ' -f1)
}
npm_packages_hash() {
    echo $(md5sum <(ls -a ./$JS_DIR/node_modules 2>&1) | cut -d' ' -f1)
}

npm_json_pre_hash=$(npm_json_hash)
npm_lock_pre_hash=$(npm_lock_hash)
npm_packages_pre_hash=$(npm_packages_hash)

npm_installed=0

# $1 is the reason
npm_install() {
    local sentence='Installing npm packages. Reason:'

    if [ "$npm_installed" = '1' ]; then # avoid repeats
        return
    fi

    echo "$sentence $1"

    if [ -f ./$JS_DIR/package-lock.json ]; then
        cd ./$JS_DIR || exit 1
        tmp=$(mktemp) # This will avoid concurrency problems
        if ! npm ci --force --cache "./node_modules/.$tmp"; then
            rm -rf "./node_modules/.$tmp"
            cd ../../../
            exit 1
        fi
        rm -rf "./node_modules/.$tmp"
        cd ../../../
    fi

    npm_installed=1
}
if [ "$FORCE" = '1' ]; then
    npm_install "by force"
fi
if ! [ -d ./$JS_DIR/node_modules ]; then
    npm_install 'the /node_modules directory does not exist'
fi
if [ "$npm_json_pre_hash" != "$LAST_PULL_NPM_JSON_POST_HASH" ]; then
    npm_install 'a change around the package.json file has been detected since the last remembered pull'
fi
if [ "$npm_lock_pre_hash" != "$LAST_PULL_NPM_LOCK_POST_HASH" ]; then
    npm_install 'a change around the package-lock.json file has been detected since the last remembered pull'
fi
if [ "$npm_packages_pre_hash" != "$LAST_PULL_NPM_PACKAGES_POST_HASH" ]; then
    npm_install 'a change around the /node_modules packages has been detected since the last remembered pull'
fi
if [ "$SALT" != "$LAST_PULL_SALT" ]; then
    npm_install 'the salt has changed'
fi

npm_json_post_hash=$(npm_json_hash)
npm_lock_post_hash=$(npm_lock_hash)
npm_packages_post_hash=$(npm_packages_hash)
# << NPM install

# >> Composer install (for @PHP octopurs workers)
PHP_OCTO_DIR="run/bak/php/octo"
composer_json_hash() {
    echo $(md5sum <(cat ./$PHP_OCTO_DIR/composer.json 2>&1) | cut -d' ' -f1)
}
composer_lock_hash() {
    echo $(md5sum <(cat ./$PHP_OCTO_DIR/composer.lock 2>&1) | cut -d' ' -f1)
}
composer_vendor_hash() {
    echo $(md5sum <(ls -a ./$PHP_OCTO_DIR/vendor 2>&1) | cut -d' ' -f1)
}

composer_json_pre_hash=$(composer_json_hash)
composer_lock_pre_hash=$(composer_lock_hash)
composer_vendor_pre_hash=$(composer_vendor_hash)

composer_installed=0

composer_install() {
    local sentence='Installing composer packages. Reason:'

    if [ "$composer_installed" = '1' ]; then
        return
    fi

    echo "$sentence $1"

    if [ -f ./$PHP_OCTO_DIR/composer.json ] && command -v composer >/dev/null 2>&1; then
        (cd ./$PHP_OCTO_DIR && composer install --no-dev --no-interaction --prefer-dist --no-progress) || exit 1
        composer_installed=1
    fi
}
if [ -f ./$PHP_OCTO_DIR/composer.json ]; then
    if [ "$FORCE" = '1' ]; then
        composer_install "by force"
    fi
    if ! [ -f ./$PHP_OCTO_DIR/vendor/autoload.php ]; then
        composer_install 'the /run/bak/php/octo/vendor/autoload.php file does not exist'
    fi
    if [ "$composer_json_pre_hash" != "$LAST_PULL_COMPOSER_JSON_POST_HASH" ]; then
        composer_install 'a change around composer.json has been detected since the last remembered pull'
    fi
    if [ "$composer_lock_pre_hash" != "$LAST_PULL_COMPOSER_LOCK_POST_HASH" ]; then
        composer_install 'a change around composer.lock has been detected since the last remembered pull'
    fi
    if [ "$composer_vendor_pre_hash" != "$LAST_PULL_COMPOSER_VENDOR_POST_HASH" ]; then
        composer_install 'a change around composer vendor packages has been detected since the last remembered pull'
    fi
    if [ "$SALT" != "$LAST_PULL_SALT" ]; then
        composer_install 'the salt has changed'
    fi
fi

composer_json_post_hash=$(composer_json_hash)
composer_lock_post_hash=$(composer_lock_hash)
composer_vendor_post_hash=$(composer_vendor_hash)
# << Composer install

# >> Build
build_env_hash() {
    md5sum <(
        docker inspect $(cat /etc/hostname) | jq -r '.[0].Config.Env'
        octopurs --version 2>/dev/null || true
        purjs --version 2>/dev/null || true
        go version 2>/dev/null || true
        rustc --version 2>/dev/null || true
        php -v 2>/dev/null | head -n 1 || true
        python3 --version 2>/dev/null || true
    ) | cut -d' ' -f1
}

build_env_pre_hash=$(build_env_hash)

built=0

# $1 is the reason
build() {
    local sentence='Building. Reason:'

    if [ "$built" = '1' ]; then # avoid repeats
        return
    fi

    echo "$sentence $1"

    if [ "$ENV" = "prod" ] && { [ "${TARGET:-auto}" = "auto" ] || [ "${TARGET:-auto}" = "js" ]; } && [ -L spago.yaml ]; then
        local spago_target
        spago_target="$(readlink spago.yaml)"
        if [ "$spago_target" != "run/bak/js/spago.js.yaml" ]; then
            echo "Error: expected spago.yaml -> run/bak/js/spago.js.yaml in prod JS/octopurs mode, got '$spago_target'" >&2
            return 1
        fi
    fi

    if command -v octopurs >/dev/null 2>&1; then
        echo "Using $(octopurs --version) ($(command -v octopurs))"
    elif command -v purjs >/dev/null 2>&1; then
        echo "Using $(purjs --version) ($(command -v purjs))"
    fi

    # Clean stale dangling symlinks inside .spago (e.g. legacy .spago/.spago -> run/bak/js/.spago)
    # that cause purust's filesystem walker to fail with ENOENT.
    if [ -d ./run/bak/js/.spago ]; then
        find ./run/bak/js/.spago -maxdepth 2 -type l ! -exec test -e {} \; -delete 2>/dev/null || true
    fi

    local build_args=()
    local had_octopurs_backup=0
    if [ "$FORCE" = '1' ] || [ "$build_env_pre_hash" != "$LAST_PULL_BUILD_ENV_POST_HASH" ]; then
        build_args+=("-c")
        # Keep the previous .octopurs build aside so a failed clean build never leaves
        # live services (api, api-worker, api-proj) without compiled entries.
        if [ -d ./.octopurs/entries ]; then
            rm -rf ./.octopurs.prev
            mv ./.octopurs ./.octopurs.prev
            had_octopurs_backup=1
        fi
    fi

    if ! /var/www/b8x/bin/build "${build_args[@]}"; then
        if [ "$had_octopurs_backup" = '1' ] && [ -d ./.octopurs.prev ]; then
            rm -rf ./.octopurs
            mv ./.octopurs.prev ./.octopurs
        fi
        return 1
    fi
    if [ "$had_octopurs_backup" = '1' ]; then
        rm -rf ./.octopurs.prev
    fi

    echo "Building dist with Vite..."
    if [ -x ./run/bak/js/node_modules/.bin/vite ] && [ -f run/bak/js/vite.config.js ]; then
        ./run/bak/js/node_modules/.bin/vite build -c run/bak/js/vite.config.js || return 1
    elif [ -f run/bak/js/vite.config.js ]; then
        npx vite build -c run/bak/js/vite.config.js || return 1
    else
        npx vite build || return 1
    fi
    
    echo "Copying static assets..."
    cp -R public/asset dist/ 2>/dev/null || true
    cp public/robots.txt dist/ 2>/dev/null || true

    echo "Cleaning old Vite assets..."
    # Gather currently active files (JS, CSS, and Assets) from the manifest generated by Vite
    ACTIVE_FILES=$(jq -r '.[].file, .[].css[]?, .[].assets[]?' ./dist/.vite/manifest.json 2>/dev/null | grep -v '^null$' | sort -u)
    if [ -n "$ACTIVE_FILES" ]; then
        # Find files older than 7 days and delete if they uniquely don't map to the manifest
        find ./dist/assets -type f -mtime +7 | while read -r file; do
            filename=$(basename "$file")
            if ! echo "$ACTIVE_FILES" | grep -q "$filename"; then
                rm -f "$file"
                echo "Deleted discarded asset: $file"
            fi
        done
    else
        echo "Vite manifest not found or parse error. Skipping GC."
    fi

    built=1
}

run_build() {
    if ! build "$1"; then
        echo "Build failed. Skipping service updates so live containers remain untouched." >&2
        if [ -n "${OUTPUT_FILE:-}" ]; then
            cat <<ENVS > "$OUTPUT_FILE"
LAST_PULL_NPM_JSON_PRE_HASH="$npm_json_pre_hash"
LAST_PULL_NPM_LOCK_PRE_HASH="$npm_lock_pre_hash"
LAST_PULL_NPM_PACKAGES_PRE_HASH="$npm_packages_pre_hash"
LAST_PULL_NPM_JSON_POST_HASH="$npm_json_post_hash"
LAST_PULL_NPM_LOCK_POST_HASH="$npm_lock_post_hash"
LAST_PULL_NPM_PACKAGES_POST_HASH="$npm_packages_post_hash"
LAST_PULL_COMPOSER_JSON_PRE_HASH="$composer_json_pre_hash"
LAST_PULL_COMPOSER_LOCK_PRE_HASH="$composer_lock_pre_hash"
LAST_PULL_COMPOSER_VENDOR_PRE_HASH="$composer_vendor_pre_hash"
LAST_PULL_COMPOSER_JSON_POST_HASH="$composer_json_post_hash"
LAST_PULL_COMPOSER_LOCK_POST_HASH="$composer_lock_post_hash"
LAST_PULL_COMPOSER_VENDOR_POST_HASH="$composer_vendor_post_hash"
LAST_PULL_BUILD_ENV_PRE_HASH="$build_env_pre_hash"
LAST_PULL_BUILD_ENV_POST_HASH=""
LAST_PULL_SALT="$LAST_PULL_SALT"
ENVS
        fi
        exit 1
    fi
}

if [ "$FORCE" = '1' ]; then
    run_build "by force"
fi
if [ -f ./octopurs.toml ] && ! [ -d ./.octopurs/entries ]; then
    run_build 'the /.octopurs/entries directory does not exist'
fi
if ! [ -d ./output ]; then
    run_build 'the /output directory does not exist'
fi
if ! [ -d ./dist ]; then
    run_build 'the /dist directory does not exist'
fi
if [ "$build_env_pre_hash" != "$LAST_PULL_BUILD_ENV_POST_HASH" ]; then
    run_build 'a change around envs or compiler versions has been detected since the last remembered pull'
fi
if [ "$HEAD_COMMIT" != "$PREV_HEAD_COMMIT" ]; then
    run_build 'the head commit has just been changed'
fi
if [ "$SALT" != "$LAST_PULL_SALT" ]; then
    run_build 'the salt has changed'
fi
if [ "$npm_installed" == '1' ]; then
    run_build 'npm packages have been (re)installed'
fi
if [ "$composer_installed" == '1' ]; then
    run_build 'composer packages have been (re)installed'
fi

build_env_post_hash=$(build_env_hash)
# << Build

# >> Service auto-update
service_updated=0

# $1 is the reason
update_service() {
    local sentence="Performing a rolling restart of the containers of the services (api, api-worker, api-proj...). Reason:"

    if [ "$service_updated" = '1' ]; then # avoid repeats
        return
    fi

    echo "$sentence $1"

    docker service update --force -d core_api >/dev/null
    docker service update --force -d core_api-worker >/dev/null
    docker service update --force -d core_api-proj >/dev/null

    for proj_service in $(docker service ls --format '{{.Name}}' | grep -E '_proj-'); do
        docker service update --force -d "$proj_service" >/dev/null
    done

    service_updated=1 
}
if [ "$FORCE" = '1' ]; then
    update_service "by force"
fi
if [ "$HEAD_COMMIT" != "$PREV_HEAD_COMMIT" ]; then
    update_service 'the head commit has just been changed'
fi
if [ "$built" == "1" ]; then
    update_service 'a new build has been made'
fi
if [ "$SALT" != "$LAST_PULL_SALT" ]; then
    update_service "the salt has changed"
fi
# << Service auto-update

cat <<ENVS > $OUTPUT_FILE
LAST_PULL_NPM_JSON_PRE_HASH="$npm_json_pre_hash"
LAST_PULL_NPM_LOCK_PRE_HASH="$npm_lock_pre_hash"
LAST_PULL_NPM_PACKAGES_PRE_HASH="$npm_packages_pre_hash"
LAST_PULL_NPM_JSON_POST_HASH="$npm_json_post_hash"
LAST_PULL_NPM_LOCK_POST_HASH="$npm_lock_post_hash"
LAST_PULL_NPM_PACKAGES_POST_HASH="$npm_packages_post_hash"
LAST_PULL_COMPOSER_JSON_PRE_HASH="$composer_json_pre_hash"
LAST_PULL_COMPOSER_LOCK_PRE_HASH="$composer_lock_pre_hash"
LAST_PULL_COMPOSER_VENDOR_PRE_HASH="$composer_vendor_pre_hash"
LAST_PULL_COMPOSER_JSON_POST_HASH="$composer_json_post_hash"
LAST_PULL_COMPOSER_LOCK_POST_HASH="$composer_lock_post_hash"
LAST_PULL_COMPOSER_VENDOR_POST_HASH="$composer_vendor_post_hash"
LAST_PULL_BUILD_ENV_PRE_HASH="$build_env_pre_hash"
LAST_PULL_BUILD_ENV_POST_HASH="$build_env_post_hash"
LAST_PULL_SALT="$SALT"
ENVS

