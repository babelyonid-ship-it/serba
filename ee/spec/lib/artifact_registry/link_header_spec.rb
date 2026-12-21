# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe ArtifactRegistry::LinkHeader, :aggregate_failures, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  subject(:link_header) { described_class.new(header) }

  let(:first_url) { 'https://ar.example.com/p?cursor=c1' }
  let(:second_url) { 'https://ar.example.com/p?cursor=c2' }
  let(:header) { format(template, first: first_url, second: second_url) }

  def read_links
    link_header.links.map { |link| [link.target, link.rels] }
  end

  def expected_links
    urls = { first: first_url, second: second_url }

    expected.map { |key, rels| [urls.fetch(key), rels] }
  end

  context 'when the header is absent or blank' do
    where(:header) { [nil, '', '  '] }

    with_them do
      it 'reads no links and skips nothing' do
        expect(link_header.links).to be_empty
        expect(link_header.skipped_relation?('next')).to be(false)
      end
    end
  end

  context 'when every entry is well formed' do
    where(:template, :expected) do
      [
        ['<%<first>s>; rel="next", <%<second>s>; rel="prev"', [[:first, %w[next]], [:second, %w[prev]]]],
        ['<%<first>s>; rel=next', [[:first, %w[next]]]],
        ['<%<first>s> ;rel = "next"', [[:first, %w[next]]]],
        ['<%<first>s>; rel="prev next"', [[:first, %w[prev next]]]],
        ['<%<first>s>; REL="NEXT"', [[:first, %w[next]]]],
        ['<%<first>s>; rel="next-archive"', [[:first, %w[next-archive]]]],
        ['<%<first>s>; myrel="next"; rel="prev"', [[:first, %w[prev]]]],
        ['<%<first>s>; rel="next"; rel="prev"', [[:first, %w[next]]]],
        ['<%<first>s>; title="see rel=next"', [[:first, []]]],
        ['<%<first>s>; title="a; rel=next"; rel="prev"', [[:first, %w[prev]]]],
        ['<%<first>s>; title="see, rel=next"; rel="prev"', [[:first, %w[prev]]]],
        ['<%<first>s>; title="a\"b; rel=prev"; rel="next"', [[:first, %w[next]]]],
        [%(<%<first>s>; title='see rel="next"'; rel="prev"), [[:first, %w[prev]]]],
        [%(<%<first>s>; rel='next'), [[:first, %w[next]]]],
        ['<%<first>s>', [[:first, []]]]
      ]
    end

    with_them do
      it 'reads each link with the tokens of its own first rel parameter and skips nothing' do
        expect(read_links).to eq(expected_links)
        expect(link_header.skipped_relation?('next')).to be(false)
      end
    end
  end

  context 'when the target holds what the shared parser cannot read' do
    let(:header) { %(<#{target}>; rel="self") }

    where(:target) do
      [
        'https://ar.example.com/p?cursor=a,b',
        'https://ar.example.com/a b?cursor=x',
        'https://ar.example.com/p?a=1;rel=next'
      ]
    end

    with_them do
      it 'reads the whole target and leaves its validity to the caller' do
        expect(read_links).to eq([[target, %w[self]]])
      end
    end

    context 'when the target is longer than 500 characters' do
      let(:target) { "https://ar.example.com/p?cursor=#{'x' * 520}" }

      it 'reads the whole target' do
        expect(read_links).to eq([[target, %w[self]]])
      end
    end
  end

  context 'when an entry breaks the grammar' do
    where(:template, :expected, :skipped_next) do
      [
        ['<%<first>s>; title="5; rel="next"', [], true],
        ['<%<first>s>; title="5; rel="next"; rel="nofollow"', [], true],
        ['<%<first>s> rel="next"', [], true],
        ['<%<first>s>; title="5, <%<second>s>; rel="next"', [], true],
        [%(<%<first>s>; title='5, <%<second>s>; rel='next'), [], true],
        ['<%<first>s>; title="5, <%<second>s>; rel=next; type="text/html"', [], true],
        ['<%<first>s>; title="5, <%<second>s>; rel=next', [], true],
        [%(<%<first>s>; title='5, <%<second>s>; rel=next), [], true],
        [%(<%<first>s>; title="5, <%<second>s>; rel='next'), [], true],
        ['<%<first>s>; bad@; title="a, <%<second>s>; rel=next, foo"', [], true],
        ['<%<first>s>; title="a, <%<second>s>; rel=next, <%<first>s>; rel=prev\\', [], true],
        ['<%<first>s>; title=5"; rel="prev", <%<second>s>; rel="next"', [[:second, %w[next]]], false],
        [%(<%<first>s>; title=a<b; rel="prev", <%<second>s>; rel='next'), [[:second, %w[next]]], false],
        ['<%<first>s; rel="next", <%<second>s>; rel="prev"', [[:second, %w[prev]]], true],
        ['<%<first>s; rel="prev", <%<second>s>; rel="next"', [[:second, %w[next]]], false],
        ['<%<first>s>; x-rel="next"; rel="prev" junk', [], false],
        ['<%<first>s>; title="unclosed; my-rel="next"; rel="prev"', [], false],
        ['<%<first>s>; =next', [], false],
        ['junk', [], false]
      ]
    end

    with_them do
      it 'drops the entry, resumes at the next link, and tells whether the skipped span names next' do
        expect(read_links).to eq(expected_links)
        expect(link_header.skipped_relation?('next')).to be(skipped_next)
      end
    end
  end

  context 'when a skipped span names a relation other than next' do
    let(:template) { '<%<first>s>; title=5"; rel="prev", <%<second>s>; rel="next"' }

    it 'reports the span by the relation it names' do
      expect(link_header.skipped_relation?('prev')).to be(true)
      expect(link_header.skipped_relation?('next')).to be(false)
    end
  end

  context 'when a link names a relation' do
    let(:template) { '<%<first>s>; rel="next", <%<second>s>; rel="prev"' }

    it 'reports the relation a parsed link names' do
      expect(link_header.relation?('next')).to be(true)
      expect(link_header.relation?('prev')).to be(true)
      expect(link_header.relation?('last')).to be(false)
    end
  end
end
