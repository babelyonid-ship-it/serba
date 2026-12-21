# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Highlight, feature_category: :source_code_management do
  include RepoHelpers

  let(:project) { create(:project, :repository) }
  let(:repository) { project.repository }

  describe 'language provided' do
    let(:highlighter) do
      described_class.new('foo.erb', 'bar', language: 'erb?parent=json')
    end

    it 'sets correct lexer' do
      expect(highlighter.lexer.tag).to eq 'erb'
      expect(highlighter.lexer.parent.tag).to eq 'json'
    end
  end

  describe '#highlight' do
    let(:refusal) { _('This file could not be displayed because it took too long to render.') }
    let(:plain_text_file_name) { "test.txt" }
    let(:plain_text_content) { "plain text contents" }
    let(:file_name) { 'test.lisp' }
    let(:content) { "(make-pathname :defaults name\n:type \"assem\")" }
    let(:multiline_content) do
      %q(
      def test(input):
        """This is line 1 of a multi-line comment.
        This is line 2.
        """
      )
    end

    it 'includes line IDs by default' do
      html = Nokogiri::HTML5(described_class.highlight(file_name, content))
      lines = html.search('.line')

      expect(lines.pluck('id')).to eq(%w[LC1 LC2])
    end

    it 'omits line IDs when suppress_line_ids is true', :aggregate_failures do
      html = Nokogiri::HTML5(described_class.highlight(file_name, content, suppress_line_ids: true))
      lines = html.search('.line')

      expect(lines).to be_present
      expect(lines.pluck('id')).to all(be_nil)
    end

    it 'highlights' do
      expected = %[<span id="LC1" class="line" data-lang="common_lisp"><span class="p">(</span><span class="nb">make-pathname</span> <span class="ss">:defaults</span> <span class="nv">name</span></span>
<span id="LC2" class="line" data-lang="common_lisp"><span class="ss">:type</span> <span class="s">"assem"</span><span class="p">)</span></span>]

      expect(described_class.highlight(file_name, content)).to eq(expected)
    end

    it 'returns plain version for unknown lexer context' do
      result = described_class.highlight(plain_text_file_name, plain_text_content)

      expect(result).to eq(%(<span id="LC1" class="line" data-lang="plaintext">plain text contents</span>))
    end

    it 'avoids attributes when used on diff' do
      expected = %[<span class="line" data-lang="common_lisp"><span class="p">(</span><span class="nb">make-pathname</span> <span class="ss">:defaults</span> <span class="nv">name</span></span>
<span class="line" data-lang="common_lisp"><span class="ss">:type</span> <span class="s">"assem"</span><span class="p">)</span></span>]

      expect(described_class.highlight(file_name, content, used_on: :diff)).to eq(expected)
    end

    it 'includes line IDs when suppress_line_ids: false overrides used_on: :diff' do
      result = described_class.highlight(file_name, content, used_on: :diff, suppress_line_ids: false)
      html = Nokogiri::HTML(result)
      lines = html.search('.line')

      expect(lines.pluck('id')).to eq(%w[LC1 LC2])
    end

    context 'when content is too long to be highlighted' do
      let(:result) { described_class.highlight(file_name, content) } # content is 44 bytes

      before do
        stub_config(extra: { 'maximum_text_highlight_size_kilobytes' => 0.0001 }) # 1.024 bytes
      end

      it 'returns plain version for long content' do
        expect(result).to eq(%[<span id="LC1" class="line" data-lang="plaintext">(make-pathname :defaults name</span>\n<span id="LC2" class="line" data-lang="plaintext">:type "assem")</span>])
      end
    end

    it 'highlights multi-line comments' do
      result = described_class.highlight(file_name, multiline_content)
      html = Nokogiri::HTML(result)
      lines = html.search('.s')

      expect(lines.count).to eq(3)
      expect(lines[0].text).to eq('"""This is line 1 of a multi-line comment.')
      expect(lines[1].text).to eq('        This is line 2.')
      expect(lines[2].text).to eq('        """')
    end

    context 'diff highlighting' do
      let(:file_name) { 'test.diff' }
      let(:content) { "+aaa\n+bbb\n- ccc\n ddd\n" }
      let(:expected) do
        %q(<span id="LC1" class="line" data-lang="diff"><span class="gi">+aaa</span></span>
<span id="LC2" class="line" data-lang="diff"><span class="gi">+bbb</span></span>
<span id="LC3" class="line" data-lang="diff"><span class="gd">- ccc</span></span>
<span id="LC4" class="line" data-lang="diff"> ddd</span>)
      end

      it 'highlights each line properly' do
        result = described_class.highlight(file_name, content)

        expect(result).to eq(expected)
      end

      context 'when start line number is set' do
        let(:expected) do
          %q(<span id="LC10" class="line" data-lang="diff"><span class="gi">+aaa</span></span>
<span id="LC11" class="line" data-lang="diff"><span class="gi">+bbb</span></span>
<span id="LC12" class="line" data-lang="diff"><span class="gd">- ccc</span></span>
<span id="LC13" class="line" data-lang="diff"> ddd</span>)
        end

        it 'highlights each line properly' do
          result = described_class.new(file_name, content).highlight(content, context: { line_number: 10 })

          expect(result).to eq(expected)
        end
      end
    end

    describe 'with CRLF' do
      let(:branch) { 'crlf-diff' }
      let(:path) { 'files/whitespace' }
      let(:blob) { repository.blob_at_branch(branch, path) }
      let(:lines) do
        described_class.highlight(blob.path, blob.data).lines
      end

      it 'strips extra LFs' do
        expect(lines[0]).to eq("<span id=\"LC1\" class=\"line\" data-lang=\"plaintext\">test  </span>")
      end
    end

    it 'links dependencies via DependencyLinker' do
      allow(Gitlab::DependencyLinker).to receive(:linker).and_return(Gitlab::DependencyLinker::GemfileLinker)

      expect(Gitlab::DependencyLinker).to receive(:link)
        .with(
          'Gemfile', 'Contents', anything,
          used_on: :blob, linker: Gitlab::DependencyLinker::GemfileLinker
        ).and_call_original

      described_class.highlight('Gemfile', 'Contents')
    end

    context 'when reusing a highlighter' do
      let(:highlighter) { described_class.new(file_name, content) }

      context 'with an unsupported path' do
        let(:file_name) { 'file.name' }

        it 'selects a linker once and preserves each highlighted result', :aggregate_failures do
          expect(Gitlab::DependencyLinker).to receive(:linker).with(file_name).once.and_call_original

          first_result = highlighter.highlight('First')
          second_result = highlighter.highlight('Second')

          expect(first_result).to eq('<span id="LC1" class="line" data-lang="plaintext">First</span>')
          expect(second_result).to eq('<span id="LC1" class="line" data-lang="plaintext">Second</span>')
        end
      end

      context 'with a supported path' do
        let(:file_name) { 'Gemfile' }
        let(:dependency_linker) { class_double(Gitlab::DependencyLinker::GemfileLinker) }

        it 'links on every call for a supported path', :aggregate_failures do
          expect(Gitlab::DependencyLinker).to receive(:linker).with(file_name).once.and_return(dependency_linker)
          expect(dependency_linker).to receive(:link)
            .with('First', a_string_including('First'))
            .and_return('linked first')
          expect(dependency_linker).to receive(:link)
            .with('Second', a_string_including('Second'))
            .and_return('linked second')

          expect(highlighter.highlight('First')).to eq('linked first')
          expect(highlighter.highlight('Second')).to eq('linked second')
        end
      end
    end

    context 'timeout' do
      subject(:highlight) { described_class.new('file.rb', 'begin', language: 'ruby').highlight('Content') }

      before do
        allow(Gitlab::RenderTimeout).to receive(:timeout).and_raise(Timeout::Error)
        allow(Gitlab::ErrorTracking).to receive(:log_exception)
      end

      it 'falls back to plaintext on timeout' do
        expect(Rouge::Lexers::PlainText).to receive(:lex).and_call_original

        highlight
      end

      it 'preserves suppress_line_ids in the fallback' do
        highlighter = described_class.new('file.rb', 'begin', language: 'ruby')

        expect(highlighter).to receive(:highlight_plain)
          .with('Content', suppress_line_ids: true).and_call_original

        highlighter.highlight('Content', used_on: :diff)
      end

      it 'logs a warning with timeout message' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception).with(
          instance_of(Timeout::Error),
          {
            message: 'Syntax highlighting timeout.',
            lexer_tag: 'ruby',
            text_length: 7
          }
        )

        highlight
      end

      it 'logs the fallback duration' do
        expect(Gitlab::AppJsonLogger).to receive(:info).with(
          a_hash_including(
            'message' => 'Fallback to plain highlighting',
            'plain_fallback_duration_s' => an_instance_of(Float),
            'fallback_reason' => 'timeout',
            'text_length' => 7,
            'lexer_tag' => 'ruby',
            'sidekiq' => false
          )
        )

        highlight
      end

      it 'leaves the plain fallback unbounded unless the caller opts in' do
        expect(highlight).to include('id="LC1"').and exclude(refusal)
      end

      context 'when the caller opts in and the plain fallback also times out' do
        subject(:highlight) do
          described_class.new('file.rb', 'begin', language: 'ruby').highlight('Content', refuse_on_timeout: true)
        end

        it 'refuses to render rather than raising' do
          expect(highlight).to eq(%(<span id="LC1" class="line" data-lang="plaintext">#{refusal}</span>))
        end
      end
    end

    context 'plain highlighting', feature_category: :source_code_management do
      let(:text) { "<b>aaaa</b>\n" * 10 }
      let(:highlighter) { described_class.new('file.txt', text) }

      subject(:highlight) { highlighter.highlight(text, plain: true, refuse_on_timeout: true) }

      it 'bounds the formatting pass with a render timeout' do
        expect(Gitlab::RenderTimeout).to receive(:timeout).and_call_original

        highlight
      end

      # The budget was measured against blobs, so callers that have not been measured
      # against it keep the unbounded behaviour rather than inheriting a refusal.
      it 'does not bound the pass for callers that do not opt in' do
        expect(Gitlab::RenderTimeout).not_to receive(:timeout)

        highlighter.highlight(text, plain: true)
      end

      context 'on timeout' do
        before do
          allow(Gitlab::RenderTimeout).to receive(:timeout).and_raise(Timeout::Error)
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
        end

        it 'logs a warning with timeout message' do
          expect(Gitlab::ErrorTracking).to receive(:log_exception).with(
            instance_of(Timeout::Error),
            {
              message: 'Plain highlighting timeout.',
              text_length: text.length,
              line_count: 10
            }
          )

          highlight
        end

        # Re-emitting the blob would repeat the escaping and unicode passes that make up
        # most of the cost of the pass that just timed out. The wrapper is kept because
        # bare text renders as a collapsed, zero-height run.
        it 'refuses to render rather than re-emitting the content', :aggregate_failures do
          expect(highlight).to eq(%(<span id="LC1" class="line" data-lang="plaintext">#{refusal}</span>))
          expect(highlight).to be_html_safe
        end

        it 'omits the line ID when suppress_line_ids is true' do
          highlighted = highlighter.highlight(text, plain: true, suppress_line_ids: true, refuse_on_timeout: true)

          expect(highlighted).to eq(%(<span class="line" data-lang="plaintext">#{refusal}</span>))
        end

        it 'uses the line number supplied in the context' do
          highlighted = highlighter.highlight(text, plain: true, context: { line_number: 7 }, refuse_on_timeout: true)

          expect(highlighted).to include('id="LC7"')
        end

        # The linker maps ranges from the source text onto the highlighted markup, so
        # running it over a refusal would splice tags at meaningless offsets.
        it 'does not link dependencies into the refusal', :aggregate_failures do
          expect(Gitlab::DependencyLinker).not_to receive(:link)
          expect(Gitlab::RenderTimeout).to receive(:timeout).once.and_raise(Timeout::Error)
          expect(Gitlab::ErrorTracking).not_to receive(:log_exception)
            .with(anything, hash_including(message: 'Dependency linking timeout.'))

          described_class.new('Gemfile', text).highlight(text, plain: true, refuse_on_timeout: true)
        end
      end
    end

    context 'dependency linking', feature_category: :source_code_management do
      let(:text) { "gem 'rails'\n" }
      let(:highlighter) { described_class.new('Gemfile', text) }

      subject(:highlight) { highlighter.highlight(text, plain: true, refuse_on_timeout: true) }

      # Linking is superlinear in line count and far more expensive than the formatting
      # pass it follows, so it needs a budget of its own.
      it 'bounds the linking pass with a render timeout', :aggregate_failures do
        # One budget for the formatting pass, one for the linking pass.
        expect(Gitlab::RenderTimeout).to receive(:timeout).twice.and_call_original

        expect(highlight).to include('<a')
      end

      it 'does not bound the pass for callers that do not opt in', :aggregate_failures do
        expect(Gitlab::RenderTimeout).not_to receive(:timeout)

        expect(highlighter.highlight(text, plain: true)).to include('<a')
      end

      it 'skips the pass entirely for a file with no linker' do
        expect(Gitlab::DependencyLinker).not_to receive(:link)

        described_class.new('file.txt', text).highlight(text, plain: true, refuse_on_timeout: true)
      end

      context 'on timeout' do
        before do
          allow(Gitlab::DependencyLinker).to receive(:link).and_raise(Timeout::Error)
          allow(Gitlab::ErrorTracking).to receive(:log_exception)
        end

        it 'logs a warning naming the linker that timed out' do
          expect(Gitlab::ErrorTracking).to receive(:log_exception).with(
            instance_of(Timeout::Error),
            {
              message: 'Dependency linking timeout.',
              linker: 'Gitlab::DependencyLinker::GemfileLinker',
              text_length: text.length,
              line_count: 1
            }
          )

          highlight
        end

        # Links are additive, so dropping them still leaves the highlighted file complete.
        # This is why linking degrades instead of refusing the way the formatting pass does.
        it 'returns the highlighted content without links', :aggregate_failures do
          expect(highlight).to include('id="LC1"', 'rails')
          expect(highlight).to exclude('<a', refusal)
        end
      end
    end

    context 'when highlighting raises an error' do
      before do
        allow(Rouge::Formatters::HTMLGitlab).to receive(:format).and_call_original
        allow(Rouge::Formatters::HTMLGitlab).to receive(:format)
          .with(anything, hash_including(:tag)).and_raise(StandardError)
      end

      it 'preserves suppress_line_ids in the fallback' do
        highlighter = described_class.new('file.rb', 'begin', language: 'ruby')

        expect(highlighter).to receive(:highlight_plain)
          .with('Content', suppress_line_ids: true).and_call_original

        highlighter.highlight('Content', used_on: :diff)
      end

      it 'logs the fallback duration' do
        expect(Gitlab::AppJsonLogger).to receive(:info).with(
          a_hash_including(
            'message' => 'Fallback to plain highlighting',
            'fallback_reason' => 'error'
          )
        )

        described_class.new('file.rb', 'begin', language: 'ruby').highlight('Content')
      end
    end

    it 'increments usage counter', :prometheus do
      described_class.highlight(file_name, content)

      gitlab_highlight_usage_counter = Gitlab::Metrics.client.get(:gitlab_highlight_usage)

      expect(gitlab_highlight_usage_counter.get(used_on: :blob)).to eq(1)
      expect(gitlab_highlight_usage_counter.get(used_on: :diff)).to eq(0)
    end

    context 'when used_on is specified' do
      it 'increments usage counter', :prometheus do
        described_class.highlight(file_name, content, used_on: :diff)

        gitlab_highlight_usage_counter = Gitlab::Metrics.client.get(:gitlab_highlight_usage)

        expect(gitlab_highlight_usage_counter.get(used_on: :diff)).to eq(1)
        expect(gitlab_highlight_usage_counter.get(used_on: :blob)).to eq(0)
      end

      it 'links dependencies via DependencyLinker' do
        allow(Gitlab::DependencyLinker).to receive(:linker).and_return(Gitlab::DependencyLinker::GemfileLinker)

        expect(Gitlab::DependencyLinker).to receive(:link)
          .with(
            file_name, content, anything,
            used_on: :diff, linker: Gitlab::DependencyLinker::GemfileLinker
          ).and_call_original

        described_class.highlight(file_name, content, used_on: :diff)
      end
    end
  end
end
