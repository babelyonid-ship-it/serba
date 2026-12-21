#!/usr/bin/env ruby
# frozen_string_literal: true

require 'open3'

module CI
  class ChangedFiles
    FRONTEND_EXTENSIONS = "js|cjs|mjs|vue|graphql"
    FRONTEND_FILES_FILTER = /\.(#{FRONTEND_EXTENSIONS})$/
    ESLINT_TODO_FILES = %r{\.eslint_todo/[a-z-]+\.mjs$}
    ESLINT_TODO_REMOVED_FILE_PATHS = %r{- +'([a-z/_-]+\.(#{FRONTEND_EXTENSIONS}))'}
    ESLINT_COMMAND = %w[yarn run lint:eslint --no-warn-ignored --no-error-on-unmatched-pattern --format gitlab].freeze
    PRETTIER_COMMAND = %w[yarn run prettier --check --no-error-on-unmatched-pattern].freeze
    # Keep in sync with the `lint:prettier` glob in package.json.
    PRETTIER_FILES_FILTER = /\.(graphql|js|vue)$/

    def initialize(env: ENV, args: ARGV)
      @env = env
      @args = args
    end

    private attr_reader :env, :args

    # See: https://gitlab.com/groups/gitlab-org/-/epics/16845#note_2370956250
    # for why we use `HEAD~` to compare
    def get_changed_files_in_merged_results_pipeline
      `git diff --name-only --diff-filter=d HEAD~..HEAD`.split("\n")
    end

    # @note Unlike `get_changed_files_in_merged_results_pipeline`, this includes deleted files, and lists a renamed
    #   file under its old and new paths. It returns `nil` when `git diff` fails. It captures stderr, because
    #   `fail_on_warnings` fails the job on unexpected stderr.
    def get_all_changed_files_in_merged_results_pipeline
      output, _stderr, status = Open3.capture3('git', 'diff', '--name-only', '--no-renames', 'HEAD~..HEAD')

      output.split("\n") if status.success?
    end

    def get_files_removed_from_todo_files(changed_files)
      changed_todo_files = changed_files.filter { |file| file =~ ESLINT_TODO_FILES }

      return [] if changed_todo_files.empty?

      diff = `git diff HEAD~..HEAD -- #{changed_todo_files.join(' ')}`
      diff.scan(ESLINT_TODO_REMOVED_FILE_PATHS).map(&:first)
    end

    def filter_and_get_changed_files_in_mr(filter_pattern: //)
      get_changed_files_in_merged_results_pipeline.grep(filter_pattern)
    end

    def run_eslint_for_changed_files
      puts 'Running ESLint for changed files...'

      files = filter_and_get_changed_files_in_mr(filter_pattern: FRONTEND_FILES_FILTER)
      run_command_on_files(ESLINT_COMMAND, files + get_files_removed_from_todo_files(files))
    end

    def run_prettier_for_changed_files
      puts 'Running Prettier for changed files...'

      run_command_on_files(PRETTIER_COMMAND, filter_and_get_changed_files_in_mr(filter_pattern: PRETTIER_FILES_FILTER))
    end

    def run_command_on_files(command, files)
      if files.empty?
        puts 'No files were changed. Skipping...'
        return 0
      end

      system(*command, *files)

      last_command_status.exitstatus
    end

    def last_command_status
      $?
    end

    def process_command_and_determine_exit_status
      return 0 if args.empty?

      command = args.first

      case command
      when "eslint"
        run_eslint_for_changed_files
      when "prettier"
        run_prettier_for_changed_files
      else
        warn "Unknown command: #{command}"
        1
      end
    end
  end
end

if __FILE__ == $PROGRAM_NAME
  runner = CI::ChangedFiles.new
  exit runner.process_command_and_determine_exit_status
end
