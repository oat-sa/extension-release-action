# Run with: ruby tests/backport-comment-branch.rb
require 'open3'
require 'tmpdir'
require 'yaml'

workflows = File.expand_path('../.github/workflows', __dir__)
comment = YAML.load_file(File.join(workflows, 'reuse-backport-from-comment.yaml'))
backport = YAML.load_file(File.join(workflows, 'reuse-backport-from-pr.yaml'))
caller = comment.fetch('jobs').fetch('backport').fetch('with')
abort 'Caller does not forward the validated branch' unless
  caller['TARGET_BRANCH'] == '${{ needs.gate.outputs.target_branch }}' &&
  caller['BASE_TAG'] == '${{ needs.gate.outputs.base_tag }}'

gate = comment.fetch('jobs').fetch('gate').fetch('steps').first.fetch('run')
steps = backport.fetch('jobs').fetch('backport').fetch('steps')
%w[monthly plan].each do |id|
  condition = steps.find { |step| step['id'] == id }.fetch('if')
  abort "#{id} must be skipped for an explicit branch" unless condition.include?("inputs.TARGET_BRANCH == ''")
end
pick = steps.find { |step| step['id'] == 'cherry_pick' }.fetch('run')
open_pr = steps.find { |step| step['name'] == 'Open backport pull request' }.fetch('run')

def run_step(script, env)
  script = script.gsub('${{ github.repository }}', 'test/extension')
                 .gsub('${{ steps.cherry_pick.outputs.existing_pr_number }}', '')
  stdout, stderr, status = Open3.capture3(env, 'bash', '-c', script)
  abort "#{stdout}#{stderr}" unless status.success?
  File.readlines(env.fetch('GITHUB_OUTPUT'), chomp: true)
end

Dir.mktmpdir do |dir|
  env = {
    'GITHUB_OUTPUT' => File.join(dir, 'output'),
    'GITHUB_ENV' => File.join(dir, 'env'),
    'GITHUB_REPOSITORY' => 'test/extension',
    'GITHUB_RUN_ID' => '42',
    'GITHUB_RUN_ATTEMPT' => '1',
    'GITHUB_EVENT_NAME' => 'issue_comment',
    'GITHUB_WORKFLOW_REF' => 'test/extension/.github/workflows/backport.yml@refs/heads/main',
    'SOURCE_PR_NUMBER' => '7',
    'VERSION_PREFIX' => 'v',
    'GH_TOKEN' => 'test',
    'REPO_TOKEN' => 'test',
    'BOT_USER_NAME' => 'test',
    'BOT_USER_EMAIL' => 'test@example.invalid'
  }
  stub_gh = <<~'BASH'
    gh() {
      case "$*" in
        'pr view 7 --repo test/extension --json state,mergedAt') echo '{"state":"MERGED"}' ;;
        'api repos/test/extension/git/ref/heads/release%2Fv1.2.4 --jq .ref') echo 'refs/heads/release/v1.2.4' ;;
        'pr list --repo test/extension --base release/v1.2.4 --state open '*) ;;
        'api --method GET --paginate repos/test/extension/pulls -f base=release/v1.2.4 -f state=all -F per_page=100 --jq '*)
          {
            echo '[{"base":{"repo":{"id":1}},"head":{"repo":{"id":2},"ref":"tmp-backport-pr-5-tao-2026.10-snapshot"}}]'
            if [ -n "${RESERVATION_HEAD:-}" ]; then
              printf '[{"base":{"repo":{"id":1}},"head":{"repo":{"id":1},"ref":"%s"}}]\n' "$RESERVATION_HEAD"
            fi
          } | jq -r "${!#}" ;;
        'api /repos/test/extension/pulls/7/commits '*) echo 'source-commit' ;;
        'pr view 7 --json title --jq .title') echo 'Source PR' ;;
        'pr create --title Backport #7 to release/v1.2.4 '*' --base release/v1.2.4 --head tmp-branch-backport-pr-7-42-1') ;;
        'pr list --repo test/extension --head tmp-branch-backport-pr-7-42-1 --base release/v1.2.4 '*) ;;
        'pr list --head tmp-branch-backport-pr-7-42-1 --base release/v1.2.4 '*) echo 8 ;;
        'pr comment 7 --body Opened backport pull request #8 for '*) ;;
        *) echo "Unexpected gh call: $*" >&2; return 1 ;;
      esac
    }
  BASH
  {
    'release/v1.2.4' => 'target_branch=release/v1.2.4',
    '2026-10' => 'base_tag=2026-10',
    'v1.2.3' => 'base_tag=v1.2.3',
    '1.2.3' => 'base_tag=1.2.3'
  }.each do |target, output|
    File.write(env.fetch('GITHUB_OUTPUT'), '')
    actual = run_step(stub_gh + gate, env.merge('COMMENT_BODY' => "/backport #{target}"))
    abort "Wrong route for #{target}: #{actual.inspect}" unless actual == [output, 'proceed=true']
  end

  stub_git = <<~'BASH'
    git() {
      case "$*" in
        'config --global user.name test'|'config --global user.email test@example.invalid') ;;
        'remote set-url origin '*) ;;
        'check-ref-format refs/heads/release/v1.2.4') ;;
        'fetch --no-tags origin refs/heads/release/v1.2.4:refs/remotes/origin/release/v1.2.4') ;;
        'checkout -B tmp-branch-backport-pr-7-42-1 refs/remotes/origin/release/v1.2.4') ;;
        'cherry-pick -x source-commit') ;;
        '-c remote.origin.pushurl='*' push origin tmp-branch-backport-pr-7-42-1') ;;
        *) echo "Unexpected git call: $*" >&2; return 1 ;;
      esac
    }
  BASH
  File.write(env.fetch('GITHUB_OUTPUT'), '')
  pick = pick.gsub('/tmp/backport_commits.txt', File.join(dir, 'commits'))
  branch_env = env.merge('TARGET_BRANCH' => 'release/v1.2.4')
  reserved_env = branch_env.merge('RESERVATION_HEAD' => 'tmp-backport-pr-6-tao-2026.10-snapshot')
  script = pick.gsub('${{ github.repository }}', 'test/extension')
  stdout, stderr, status = Open3.capture3(reserved_env, 'bash', '-c', stub_gh + stub_git + script)
  abort "Expected a monthly reservation error: #{stdout}#{stderr}" unless
    status.exitstatus == 1 && stdout.include?('release/v1.2.4 is reserved for a monthly backport')
  actual = run_step(stub_gh + stub_git + pick, branch_env)
  abort 'Cherry-pick did not complete' unless actual == ['conflict=false']
  env.merge!(File.readlines(env.fetch('GITHUB_ENV'), chomp: true).to_h { |line| line.split('=', 2) })
  File.write(env.fetch('GITHUB_OUTPUT'), '')
  abort 'Backport PR was not opened' unless run_step(stub_gh + open_pr, env) == ['backport_pr_number=8']
end

puts 'Backport branch, monthly line, and extension tag routes passed.'
