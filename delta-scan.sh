#!/usr/bin/env bash
echo "=========================== Starting PMD Script ==========================="
set -e

# The location of the PMD ruleset.
ruleset_location=$1
# The git reference for the branch to merge the PR into.
target_ref=$2
# The git reference for the branch containing the PR changes.
head_ref=$3
# Whether to generate a sarif report for GitHub annotations.
generate_sarif=$4
# Whether to set the classpath before the scan.
classpath_enable=$5
# Command to build the class files so that the classpath can be used.
classpath_build_command=$6
# A colon-separated list of directories containing class files - may contain wildcards or globstar syntax (**).
classpath_directory_list=$7

# Requires PMD to have already been downloaded to this location.
run_pmd="/opt/hostedtoolcache/pmd/${PMD_VERSION}/x64/pmd-bin-${PMD_VERSION}/bin/pmd"

# Create a temporary directory for storing files.
tmp_dir=$(mktemp -d)

function set_classpath {
    classpath_enable=$1
    classpath_build_command=$2
    classpath_directory_list=$3

    if [[ ${classpath_enable} == "true" ]]
    then
        # Build the class files.
        ${classpath_build_command}
        # Set the classpath.
        classpath=""
        old_ifs=$IFS
        IFS=":"
        shopt -s globstar
        for file_glob in ${classpath_directory_list}
        do
            IFS=${old_ifs}
            for directory in ${file_glob}
            do
                classpath="${classpath}:${directory}"
            done
        done
        # Reset the bash settings.
        IFS=${old_ifs}
        shopt -u globstar
        export CLASSPATH="${classpath:1}"
        echo "CLASSPATH set to ${CLASSPATH}"
    fi
}

# Create a list of the files changed by this PR.
baseline_ref=$(git merge-base "${target_ref}" "${head_ref}")
git diff --name-only "${baseline_ref}" "${head_ref}" > "${tmp_dir}/file-list.txt"
git diff --name-only "${head_ref}" "${baseline_ref}" >> "${tmp_dir}/file-list.txt"
sort -u "${tmp_dir}/file-list.txt" -o "${tmp_dir}/file-list.txt"
git diff "${baseline_ref}" "${head_ref}" > "${tmp_dir}/full-diff.txt"

# Run PMD against the baseline commit.
git checkout "${baseline_ref}"
old_file_count=0
touch "${tmp_dir}/old-files.txt"
while IFS= read -r file
do
    if [[ -f ${file} ]]
    then
        echo "${file}" >> "${tmp_dir}/old-files.txt"
        old_file_count=$((old_file_count+1))
    fi
done < "${tmp_dir}/file-list.txt"
set_classpath "${classpath_enable}" "${classpath_build_command}" "${classpath_directory_list}"
"${run_pmd}" check --cache "${tmp_dir}/pmd.cache" --file-list "${tmp_dir}/old-files.txt" -R "${ruleset_location}" -r "${tmp_dir}/old_report.txt" --no-fail-on-violation
old_issue_count=$(wc -l < "${tmp_dir}/old_report.txt")
echo "${old_issue_count} issue(s) found in ${old_file_count} old file(s) on ${baseline_ref}"

# Rerun PMD against the PR head commit.
git checkout "${head_ref}"
new_file_count=0
touch "${tmp_dir}/new-files.txt"
while IFS= read -r file
do
    if [[ -f ${file} ]]
    then
        echo "${file}" >> "${tmp_dir}/new-files.txt"
        new_file_count=$((new_file_count+1))
    fi
done < "${tmp_dir}/file-list.txt"
set_classpath "${classpath_enable}" "${classpath_build_command}" "${classpath_directory_list}"
if [[ "${generate_sarif}" == "true" ]]
then
    echo "Generating sarif.json for GitHub annotations."
    "${run_pmd}" check --cache "${tmp_dir}/pmd.cache" --file-list "${tmp_dir}/new-files.txt" -R "${ruleset_location}" --format=sarif -r "${tmp_dir}/sarif.json" --no-fail-on-violation
fi
"${run_pmd}" check --cache "${tmp_dir}/pmd.cache" --file-list "${tmp_dir}/new-files.txt" -R "${ruleset_location}" -r "${tmp_dir}/new_report.txt" --no-fail-on-violation
new_issue_count=$(wc -l < "${tmp_dir}/new_report.txt")
echo "${new_issue_count} issue(s) found in ${new_file_count} updated file(s) on ${head_ref}"

# Display the differences between the two files in the log.
diff "${tmp_dir}/old_report.txt" "${tmp_dir}/new_report.txt" || true

# Store references to the files created.
{
    echo "OLD_ISSUE_COUNT=${old_issue_count}"
    echo "NEW_ISSUE_COUNT=${new_issue_count}"
    echo "OLD_REPORT_FILE=${tmp_dir}/old_report.txt"
    echo "NEW_REPORT_FILE=${tmp_dir}/new_report.txt"
    if [[ "${generate_sarif}" == "true" ]]
    then
        echo "SARIF_REPORT_FILE=${tmp_dir}/sarif.json"
    fi
    echo "FULL_DIFF_FILE=${tmp_dir}/full-diff.txt"
    echo "HEAD_REF=$(git rev-parse "${head_ref}")"
    echo "BASELINE_REF=${baseline_ref}"
} >> "${GITHUB_ENV}"

set +e
echo "=========================== Finishing PMD Script =========================="
