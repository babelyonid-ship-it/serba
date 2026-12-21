# frozen_string_literal: true

module Repositories
  # Finder for getting the commits to include in a changelog.
  class ChangelogCommitsFinder
    # The maximum number of commits to retrieve per page.
    #
    # This value is arbitrarily chosen. Lowering it means more Gitaly calls, but
    # less data being loaded into memory at once. Increasing it has the opposite
    # effect.
    #
    # This amount is based around the number of commits that usually go in a
    # GitLab release. Some examples for GitLab's own releases:
    #
    # * 13.6.0: 4636 commits
    # * 13.5.0: 5912 commits
    # * 13.4.0: 5541 commits
    #
    # Using this limit should result in most (very large) projects only needing
    # 5-10 Gitaly calls, while keeping memory usage at a reasonable amount.
    COMMITS_PER_PAGE = 1024

    # The regex to use for extracting the SHA of a reverted commit.
    REVERT_REGEX = /^This reverts commit (?<sha>#{Gitlab::Git::Commit::RAW_FULL_SHA_PATTERN})/i

    # The `project` argument specifies the project for which to obtain the
    # commits.
    #
    # The `from` and `to` arguments specify the range of commits to include. The
    # commit specified in `from` won't be included itself. The commit specified
    # in `to` _is_ included.
    #
    # The `per_page` argument specifies how many commits are retrieved in a single
    # Gitaly API call.
    def initialize(project:, from:, to:, per_page: COMMITS_PER_PAGE)
      @project = project
      @from = from
      @to = to
      @per_page = per_page
    end

    # Fetches all commits that have the given trailer set.
    #
    # The commits are yielded to the supplied block in batches. This allows
    # other code to process these commits in batches too, instead of first
    # having to load all commits into memory.
    #
    # Example:
    #
    #     ChangelogCommitsFinder.new(...).each_page('Changelog') do |commits|
    #       commits.each do |commit|
    #         ...
    #       end
    #     end
    def each_page(trailer, &block)
      return to_enum(__method__, trailer) unless block

      if filter_in_gitaly?(trailer)
        each_filtered_page(trailer, &block)
      else
        each_unfiltered_page(trailer, &block)
      end
    end

    private

    def each_unfiltered_page(trailer)
      offset = 0
      reverted = Set.new
      response = fetch_commits

      while response.any?
        yield commits_with_trailer(response, trailer, reverted)

        offset += response.length
        response = fetch_commits(offset)
      end

      nil
    end

    def each_filtered_page(trailer)
      reverted = Set.new
      patterns = message_patterns(trailer)
      page_token = nil

      loop do
        response = fetch_filtered_commits(patterns, page_token)
        break if response.none?

        yield commits_with_trailer(response, trailer, reverted)

        page_token = response.next_cursor
        break unless page_token
      end

      nil
    end

    # @note Commits must be processed newest first so reverts precede their targets.
    def commits_with_trailer(response, trailer, reverted)
      commits = []

      response.each do |commit|
        next if reverted.include?(commit.id)

        if (sha = revert_commit_sha(commit))
          reverted << sha
        end

        commits.push(commit) if commit.trailers.key?(trailer)
      end

      commits
    end

    # @note Git splits patterns on newlines and rejects NUL bytes.
    def filter_in_gitaly?(trailer)
      !trailer.match?(/[[:cntrl:]]/)
    end

    # @note `Repository#list_commits` always sets `ignore_case`, which the revert
    #   pattern needs to match `REVERT_REGEX`'s `/i`. Ruby checks trailer keys exactly.
    def message_patterns(trailer)
      escaped_trailer = trailer.gsub(/[\\.\[*^$]/) { |char| "\\#{char}" }

      ["^#{escaped_trailer}[[:space:]]*:", '^This reverts commit ']
    end

    def fetch_filtered_commits(patterns, page_token)
      @project.repository.list_commits(
        ref: range,
        query: patterns,
        trailers: true,
        pagination_params: { page_token: page_token, limit: @per_page }
      )
    end

    def fetch_commits(offset = 0)
      @project.repository.commits(range, limit: @per_page, offset: offset, trailers: true)
    end

    def range
      "#{@from}..#{@to}"
    end

    def revert_commit_sha(commit)
      matches = commit.description&.match(REVERT_REGEX)

      matches[:sha] if matches
    end
  end
end
