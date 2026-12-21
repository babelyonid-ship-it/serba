# frozen_string_literal: true

module Gitlab
  class Highlight
    include Gitlab::Loggable
    include Gitlab::Utils::StrongMemoize

    def self.highlight(
      blob_name, blob_content, language: nil, plain: false, context: {}, used_on: :blob,
      suppress_line_ids: nil, refuse_on_timeout: false)
      new(blob_name, blob_content, language: language)
        .highlight(blob_content, continue: false, plain: plain, context: context, used_on: used_on,
          suppress_line_ids: suppress_line_ids, refuse_on_timeout: refuse_on_timeout)
    end

    def self.too_large?(size)
      size.to_i > file_size_limit
    end

    attr_reader :blob_name

    def initialize(blob_name, blob_content, language: nil)
      @formatter = Rouge::Formatters::HTMLGitlab
      @language = language
      @blob_name = blob_name
      @blob_content = blob_content
      @gitlab_highlight_usage_counter = Gitlab::Metrics.counter(
        :gitlab_highlight_usage,
        'The number of times Gitlab::Highlight is used'
      )
    end

    def highlight(
      text, continue: false, plain: false, context: {}, used_on: :blob, suppress_line_ids: nil,
      refuse_on_timeout: false)
      @context = context
      @refuse_on_timeout = refuse_on_timeout
      @refused = false

      plain ||= self.class.too_large?(text.length)

      highlighted_text = highlight_text(text, continue: continue, plain: plain, used_on: used_on,
        suppress_line_ids: suppress_line_ids)
      # A refusal carries no file content, so there are no dependencies in it to link.
      highlighted_text = link_dependencies(text, highlighted_text, used_on: used_on) if blob_name && !@refused
      highlighted_text
    end

    def lexer
      @lexer ||= custom_language || begin
        Rouge::Lexer.guess(filename: @blob_name, source: @blob_content).new
      rescue Rouge::Guesser::Ambiguous => e
        e.alternatives.min_by(&:tag)
      end
    end

    def self.file_size_limit
      Gitlab.config.extra['maximum_text_highlight_size_kilobytes'].kilobytes
    end

    private

    attr_reader :context

    def custom_language
      return unless @language

      Rouge::Lexer.find_fancy(@language)
    end

    def highlight_text(text, continue: true, plain: false, used_on: :blob, suppress_line_ids: nil)
      @gitlab_highlight_usage_counter.increment(used_on: used_on)
      # Line IDs are suppressed for diffs by default; callers may force either way.
      suppress_line_ids = used_on == :diff if suppress_line_ids.nil?

      if plain
        highlight_plain(text, suppress_line_ids:)
      else
        highlight_rich(text, continue:, suppress_line_ids:)
      end
    end

    def highlight_plain(text, suppress_line_ids: false)
      highlighted = with_render_timeout(text, message: 'Plain highlighting timeout.') do
        format_plain(text, suppress_line_ids: suppress_line_ids)
      end
      return highlighted if highlighted

      @refused = true

      refusal_line_span(suppress_line_ids: suppress_line_ids)
    end

    def format_plain(text, suppress_line_ids: false)
      @formatter.format(Rouge::Lexers::PlainText.lex(text), **context, suppress_line_ids:).html_safe
    end

    def highlight_rich(text, continue: true, suppress_line_ids: false)
      tag = lexer.tag
      tokens = lexer.lex(text, continue: continue)
      Gitlab::RenderTimeout.timeout { @formatter.format(tokens, **context, tag:, suppress_line_ids:).html_safe }
    rescue Timeout::Error => e
      ErrorTracking.log_exception(
        e,
        message: 'Syntax highlighting timeout.',
        lexer_tag: tag,
        text_length: text.length
      )
      highlight_plain_fallback(text, reason: 'timeout', suppress_line_ids: suppress_line_ids)
    rescue StandardError
      highlight_plain_fallback(text, reason: 'error', suppress_line_ids: suppress_line_ids)
    end

    def highlight_plain_fallback(text, reason:, suppress_line_ids: false)
      start = Gitlab::Metrics::System.monotonic_time
      result = highlight_plain(text, suppress_line_ids:)
      duration_s = Gitlab::Metrics::System.monotonic_time - start

      Gitlab::AppJsonLogger.info(
        build_structured_payload_labkit(
          message: 'Fallback to plain highlighting',
          plain_fallback_duration_s: duration_s,
          fallback_reason: reason,
          text_length: text.length,
          lexer_tag: @lexer&.tag,
          sidekiq: Gitlab::Runtime.sidekiq?
        )
      )

      result
    end

    def refusal_line_span(suppress_line_ids: false)
      format_plain(
        _('This file could not be displayed because it took too long to render.'),
        suppress_line_ids: suppress_line_ids
      )
    end

    def link_dependencies(text, highlighted_text, used_on: :blob)
      return highlighted_text unless dependency_linker

      # Dropping the links still leaves the highlighted file complete, so this is not a refusal.
      with_render_timeout(text, message: 'Dependency linking timeout.', linker: dependency_linker.name) do
        Gitlab::DependencyLinker.link(blob_name, text, highlighted_text, used_on: used_on, linker: dependency_linker)
      end || highlighted_text
    end

    # @note Returns nil on timeout, so only callers that opted in are bounded.
    def with_render_timeout(text, **log_payload)
      return yield unless @refuse_on_timeout

      begin
        Gitlab::RenderTimeout.timeout { yield }
      rescue Timeout::Error => e
        ErrorTracking.log_exception(
          e,
          **log_payload,
          text_length: text.length,
          # Cost tracks line count rather than byte size, so this is the field that
          # predicts the failure.
          line_count: text.count("\n")
        )

        nil
      end
    end

    def dependency_linker
      Gitlab::DependencyLinker.linker(blob_name)
    end
    strong_memoize_attr :dependency_linker
  end
end
