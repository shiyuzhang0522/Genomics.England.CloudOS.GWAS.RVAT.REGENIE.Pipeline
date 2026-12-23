#!/usr/bin/env bash
################################################################################
# Create a CloudOS deployment branch for one Nextflow workflow
#
# Why
#   CloudOS imports main.nf and nextflow.config from the ROOT of a branch.
#   This script creates a local branch from the current commit and copies one
#   workflow folder's two files to its root. The rest of the repository stays
#   in the branch, so supporting scripts keep their paths.
#
# Usage (from anywhere inside the repository)
#   bash tools/make_deploy_branch.sh <workflow_folder> <branch>
#
# Example
#   bash tools/make_deploy_branch.sh gwas/01_shared_qc deploy/gwas-shared-qc
#
# Safety
#   - Works in a temporary worktree: your current branch and files are untouched.
#   - Stops if the branch exists (locally or on the last-fetched origin), if the
#     workflow folder has uncommitted changes, or if the root already has a
#     main.nf / nextflow.config.
#   - Never pushes. It prints the push command for you to run.
################################################################################

set -euo pipefail

die() { echo "[ERROR] $*" >&2; exit 1; }

[[ $# -eq 2 ]] || die "Usage: bash tools/make_deploy_branch.sh <workflow_folder> <branch>"

WORKFLOW="${1%/}"
BRANCH="$2"

cd "$(git rev-parse --show-toplevel)"

# ---- 1. Checks ---------------------------------------------------------------

[[ "${BRANCH}" == deploy/* ]] || die "Branch name must start with deploy/: ${BRANCH}"
git check-ref-format --branch "${BRANCH}" > /dev/null || die "Invalid branch name: ${BRANCH}"

for ref in "refs/heads/${BRANCH}" "refs/remotes/origin/${BRANCH}"; do
    if git show-ref --verify --quiet "${ref}"; then
        die "Branch already exists: ${ref}"
    fi
done

for f in main.nf nextflow.config; do
    git cat-file -e "HEAD:${WORKFLOW}/${f}" 2> /dev/null \
        || die "Not committed or missing: ${WORKFLOW}/${f}"
    if git cat-file -e "HEAD:${f}" 2> /dev/null; then
        die "The current commit already has ${f} at its root. Start from main."
    fi
done

[[ -z "$(git status --porcelain -- "${WORKFLOW}")" ]] \
    || die "Uncommitted changes in ${WORKFLOW}. Commit them first."

# ---- 2. Build the branch in a temporary worktree -----------------------------

SOURCE_COMMIT="$(git rev-parse HEAD)"
TMP_PARENT="$(mktemp -d)"
TMP_TREE="${TMP_PARENT}/deploy"

cleanup() {
    git worktree remove --force "${TMP_TREE}" 2> /dev/null || true
    rmdir "${TMP_PARENT}" 2> /dev/null || true
}
trap cleanup EXIT

git worktree add --quiet -b "${BRANCH}" "${TMP_TREE}" "${SOURCE_COMMIT}"

for f in main.nf nextflow.config; do
    cp "${TMP_TREE}/${WORKFLOW}/${f}" "${TMP_TREE}/${f}"
done

git -C "${TMP_TREE}" add main.nf nextflow.config
git -C "${TMP_TREE}" commit --quiet \
    -m "Deploy ${WORKFLOW} at repository root for CloudOS" \
    -m "Source commit: ${SOURCE_COMMIT}"

# ---- 3. Report ---------------------------------------------------------------

echo "[DONE] Branch    : ${BRANCH}"
echo "[DONE] Workflow  : ${WORKFLOW}"
echo "[DONE] Source    : ${SOURCE_COMMIT}"
echo "[DONE] Revision  : $(git rev-parse "${BRANCH}")   <- expect this in CloudOS"
echo
echo "To publish it:"
echo "  git push -u origin ${BRANCH}"
