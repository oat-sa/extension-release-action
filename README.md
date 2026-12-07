# Tao release docker action

This action used to automatically release tao extension

## Inputs

### `github_token`

## Outputs

### `release_result`

release result message: success|skip|failure

## Example usage

```
name: Relese Tao extension
on:
  pull_request:
    branches:
      - develop
    types: [closed]
jobs:
  auto-release:
    if: github.event.pull_request.merged == true
    name: Automated Tao extension release
    runs-on: ubuntu-latest
    steps:
      - name: Checkout
        uses: actions/checkout@v2
      - name: Release
        uses: oat-sa/extension-release-action@v1
        env:
          GITHUB_TOKEN: ${{ secrets.GH_TOKEN }}
        with:
          github_token: ${{ secrets.GH_TOKEN }}
```

## Monthly extension backports

On a merged extension PR, comment `/backport 2026-10`. The workflow chooses the
highest October 2026 release tag from `oat-sa/tao-community` for public extension
repos or `oat-sa/tao-construct` for private and internal extension repos.

Set these GitHub Actions repository variables on the extension repo to use
different platforms:

| Variable | Applies to | Default |
|---|---|---|
| `TAO_COMMUNITY_REPOSITORY` | Public extensions | `oat-sa/tao-community` |
| `TAO_CONSTRUCT_REPOSITORY` | Private and internal extensions | `oat-sa/tao-construct` |

Use the value `owner/repository`. A Construct override also accepts bare
`YYYY.MM[.N]` tags when it has no `construct-` tags for the requested month.
Keep the override in place until the generated backport PR publishes.

To try this with `oat-sa/test-release-extensions`, set both variables there to
`oat-sa/release-test-platform`. Use a monthly tag in the test platform repo whose
`composer.lock` pins a tagged version of `oat-sa/test-release-extensions` and
whose dependencies satisfy the extension's Composer requirements. Then post
`/backport YYYY-MM` on a merged test PR for that month.

The selected platform's `composer.lock` determines the base extension version.
If another backport for the same TAO line has already shipped, the new backport
builds on it. Wait for any open or unpublished backport for that line to publish
before requesting the next one. Versions use a fourth number, starting at
`1.1.1.1` for `1.1.1` and skipping values reserved by existing branches, tags,
or releases.

Merge the generated backport PR to publish. With the default `TAO_BUILD_FE: auto`,
changed frontend sources, build config, `package.json`, or dependency lockfiles
trigger the available Sass and bundle tasks. Paths under `locales/` are handled
by the separate locale step. When a build runs, it uses the recorded platform
dependencies and stops if installing the backported extension requires another
locked package to change. The temporary Composer files stay on the runner.

Use the caller examples in [the comment workflow](.github/workflows/reuse-backport-from-comment.yaml)
and [the merge workflow](.github/workflows/reuse-backport-release-on-merge.yaml).
Put the merge caller on the extension repository's default branch and use
`pull_request_target` with `types: [closed]` for `backport/**`. The caller
checks that the generated PR was merged and came from the same repo. GitHub
loads the caller from the default branch, so it works for older tags that
predate the workflow. Public repos covered by GitHub's default event policy
need an [Actions policy that allows this workflow](https://docs.github.com/en/actions/reference/security/securely-using-pull_request_target#default-policy-for-pull_request_target).

If an older tag contains the backport caller with the unsupported `trim()`
expression, the generated PR replaces that file with the caller from the
default branch when `SEMVER_GH_TOKEN` is set with workflow-file write access.
Without that secret, backport creation skips the refresh. The workflow preserves
any changes to the caller from the source PR.

For private dependencies, pass `SEMVER_GH_TOKEN` with read access to
the selected platform and the required private package repos, plus the existing write
access to the extension repo. Pass `CI_NPM_READ_TOKEN` if the build uses private
npm packages. Set `TAO_EXTENSION_PATH` on both callers if the extension is in a
subdirectory. The existing `/backport <extension-tag>` command is also available.

## Publishing

Actions are released as tags:

-   one tag that reflects the exact version
-   a major version tag that points to the last tag of that version

For example, when releasing the version `v1.2.3`, ensure the tag `v1` points to that version as well.
Check the code example bellow:

```shell
git fetch && git checkout main && git pull && git tag -d v1 && git tag v1 && git push origin :v1 && git push origin v1
```

## Releasing tao-release Docker image

1. Login as a user that has access and execute:

```shell
cd docker
docker build -f Dockerfile-tao-release . -t taotesting/tao-release:1.0

docker tag taotesting/tao-release:1.0 taotesting/tao-release:1.0
docker push taotesting/tao-release:1.0

docker tag taotesting/tao-release:1.0 taotesting/tao-release:latest
docker push taotesting/tao-release:latest
```

2. Check if the image is there

Access [docker hub](https://hub.docker.com/repository/docker/taotesting/tao-release).

## Creating and publishing a multi arch image

For Apple Silicon owners, and other ARM powered machine, here is how to build an publish the images.

**Note:** the image build will come together with the publication. This is needed to push directly to a repository if you want Docker Desktop to automatically manage the manifest list for you.

First you need to prepare the engine:

-   enable the `Experimental Features` in Docker (from the config options in the desktop application)
-   start the engine: `docker buildx create --use`

Build and publish a multi arch image:

```
docker buildx build --platform linux/amd64,linux/arm64 --push -t taotesting/tao-release:1.1 -f Dockerfile-tao-release .
```

**Note:** you will need to use the proper tag as it would be better to use a different version, like `1.2`, `1.3`, etc.

Tag the new image as the latest:

```
docker buildx imagetools create -t taotesting/tao-release:latest taotesting/tao-release:1.1
```

Reference:

-   https://blog.jaimyn.dev/how-to-build-multi-architecture-docker-images-on-an-m1-mac/
-   https://stackoverflow.com/questions/74066597/how-to-tag-multi-architecture-docker-image-and-push-the-newly-tagged-image
