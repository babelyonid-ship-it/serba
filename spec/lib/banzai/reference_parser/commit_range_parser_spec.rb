# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Banzai::ReferenceParser::CommitRangeParser, feature_category: :source_code_management do
  include ReferenceParserHelpers

  let(:project) { create(:project, :public) }
  let(:user) { create(:user) }
  let(:link) { empty_html_link }

  subject(:parser) { described_class.new(Banzai::RenderContext.new(project, user)) }

  describe '#nodes_visible_to_user' do
    context 'when the link has a data-project attribute' do
      before do
        link['data-project'] = project.id.to_s
      end

      it_behaves_like "referenced feature visibility", "repository"

      it 'includes the link if can_read_reference? returns true' do
        expect(parser).to receive(:can_read_reference?).with(user, project, link).and_return(true)

        expect(parser.nodes_visible_to_user(user, [link])).to contain_exactly(link)
      end

      it 'excludes the link if can_read_reference? returns false' do
        expect(parser).to receive(:can_read_reference?).with(user, project, link).and_return(false)

        expect(parser.nodes_visible_to_user(user, [link])).to be_empty
      end
    end

    context 'when the link does not have a data-project attribute' do
      it 'returns the nodes' do
        expect(parser.nodes_visible_to_user(user, [link])).to match_array([link])
      end
    end
  end

  describe '#referenced_by' do
    context 'when the link has a data-project attribute' do
      before do
        link['data-project'] = project.id.to_s
      end

      context 'when the link as a data-commit-range attribute' do
        before do
          link['data-commit-range'] = '123..456'
        end

        it 'returns an Array of commit ranges' do
          range = instance_double(CommitRange)

          expect(parser).to receive(:find_object)
            .with(project, '123..456')
            .and_return(range)

          expect(parser.referenced_by([link])).to eq([range])
        end

        it 'returns an empty Array when the commit range could not be found' do
          expect(parser).to receive(:find_object)
            .with(project, '123..456')
            .and_return(nil)

          expect(parser.referenced_by([link])).to eq([])
        end
      end

      context 'when the link does not have a data-commit-range attribute' do
        it 'returns an empty Array' do
          expect(parser.referenced_by([link])).to eq([])
        end
      end
    end

    context 'when the link does not have a data-project attribute' do
      it 'returns an empty Array' do
        expect(parser.referenced_by([link])).to eq([])
      end
    end
  end

  describe '#commit_range_ids_per_project' do
    before do
      link['data-project'] = project.id.to_s
    end

    it 'returns a Hash containing range IDs per project' do
      link['data-commit-range'] = '123..456'

      hash = parser.commit_range_ids_per_project([link])

      expect(hash).to be_an_instance_of(Hash)

      expect(hash[project.id].to_a).to eq(['123..456'])
    end

    it 'does not add a project when the data-commit-range attribute is empty' do
      hash = parser.commit_range_ids_per_project([link])

      expect(hash).to be_empty
    end
  end

  describe '#find_ranges' do
    it 'returns an Array of range objects' do
      range = instance_double(CommitRange)

      expect(parser).to receive(:find_object)
        .with(project, '123..456')
        .and_return(range)

      expect(parser.find_ranges(project, ['123..456'])).to eq([range])
    end

    it 'skips ranges that could not be found' do
      expect(parser).to receive(:find_object)
        .with(project, '123..456')
        .and_return(nil)

      expect(parser.find_ranges(project, ['123..456'])).to eq([])
    end
  end

  describe '#find_object' do
    let(:range) { instance_double(CommitRange) }

    context 'when the range has valid commits' do
      it 'returns the commit range' do
        expect(CommitRange).to receive(:new).and_return(range)
        expect(range).to receive(:valid_commits?).and_return(true)

        expect(parser.find_object(project, '123..456')).to eq(range)
      end
    end

    context 'when the range does not have any valid commits' do
      it 'returns nil' do
        expect(CommitRange).to receive(:new).and_return(range)
        expect(range).to receive(:valid_commits?).and_return(false)

        expect(parser.find_object(project, '123..456')).to be_nil
      end
    end

    context 'in group context' do
      it 'returns nil' do
        group = create(:group)

        expect(parser.find_object(group, '123..456')).to be_nil
      end
    end
  end

  context 'when checking commits ranges on another projects', :request_store do
    let!(:control_links) do
      [commit_range_link]
    end

    let!(:actual_links) do
      control_links + [commit_range_link, commit_range_link]
    end

    def commit_range_link
      project = create(:project, :repository, :public)

      Nokogiri::HTML.fragment(%(<a data-commit-range="123...456" data-project="#{project.id}"></a>)).children[0]
    end

    it_behaves_like 'no project N+1 queries'
  end
end
