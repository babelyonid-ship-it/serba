# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::Gitlab::Search::RecentWikiPages, feature_category: :wiki do
  let(:parent_type) { :project }

  def create_item(content:, parent:)
    create(:wiki_page_meta, title: content, project: parent)
  end

  it_behaves_like 'search recent items'

  describe 'deleted wiki pages', :clean_gitlab_redis_shared_state do
    let_it_be(:user) { create(:user) }
    let_it_be(:project) { create(:project, :public) }
    let_it_be(:recent_items) { described_class.new(user: user) }

    it 'does not return deleted wiki pages in search results' do
      item = create(:wiki_page_meta, title: 'matching item', project: project)
      recent_items.log_view(item)

      item.update_column(:deleted_at, Time.current)

      expect(recent_items.search('matching')).to be_empty
    end

    it 'does not return deleted wiki pages in latest_with_timestamps' do
      item = create(:wiki_page_meta, title: 'viewed page', project: project)
      recent_items.log_view(item)

      item.update_column(:deleted_at, Time.current)

      expect(recent_items.latest_with_timestamps).to be_empty
    end
  end

  describe 'organization filtering', :clean_gitlab_redis_shared_state do
    let_it_be(:organization) { create(:organization, :isolated) }
    let_it_be(:other_organization) { create(:organization) }
    let_it_be(:user) { create(:user, organization: organization) }
    let_it_be(:project) { create(:project, :public, organization: organization) }
    let_it_be(:other_project) { create(:project, :public, organization: other_organization) }
    let_it_be(:group) { create(:group, :public, organization: organization) }
    let_it_be(:other_group) { create(:group, :public, organization: other_organization) }
    let_it_be(:project_meta) { create(:wiki_page_meta, title: 'wiki page', project: project) }
    let_it_be(:other_project_meta) { create(:wiki_page_meta, title: 'wiki page', project: other_project) }
    let_it_be(:group_meta) { create(:wiki_page_meta, title: 'wiki page', namespace: group) }
    let_it_be(:other_group_meta) { create(:wiki_page_meta, title: 'wiki page', namespace: other_group) }

    subject(:recent_items) { described_class.new(user: user, **kwargs) }

    before do
      stub_current_organization(organization)

      [project_meta, other_project_meta, group_meta, other_group_meta].each do |item|
        described_class.new(user: user).log_view(item)
      end
    end

    context 'when organization_id is given' do
      let(:kwargs) { { organization_id: organization.id } }

      it 'returns only wiki pages from the organization', :aggregate_failures do
        expect(recent_items.search('wiki')).to contain_exactly(project_meta, group_meta)
        expect(recent_items.latest_with_timestamps.keys).to contain_exactly(project_meta, group_meta)
      end
    end

    context 'when organization_id is not given' do
      let(:kwargs) { {} }

      it 'returns wiki pages from all organizations', :aggregate_failures do
        all_metas = [project_meta, other_project_meta, group_meta, other_group_meta]

        expect(recent_items.search('wiki')).to match_array(all_metas)
        expect(recent_items.latest_with_timestamps.keys).to match_array(all_metas)
      end
    end
  end
end
