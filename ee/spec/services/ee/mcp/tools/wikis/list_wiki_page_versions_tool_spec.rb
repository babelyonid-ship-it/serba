# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::Wikis::ListWikiPageVersionsTool, :clean_gitlab_redis_repository_cache,
  feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:group, freeze: false) { create(:group) }

  let(:params) { { slug: 'home', group_id: group.full_path } }
  let(:tool) { described_class.new(current_user: user, params: params, access_token: nil) }

  before_all do
    group.add_developer(user)
  end

  describe '#build_variables' do
    context 'when group_id is a numeric ID' do
      let(:params) { { slug: 'home', group_id: group.id.to_s } }

      it 'resolves the numeric ID to the group global ID' do
        expect(tool.build_variables[:namespaceId]).to eq(group.to_global_id.to_s)
      end
    end
  end

  describe '#execute' do
    shared_examples 'a group wiki the user cannot access' do
      let(:result) { tool.execute }

      it 'returns a not-found message without exposing wiki data', :aggregate_failures do
        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include(
          "Wiki page '#{params[:slug]}' not found"
        )
        expect(::Mcp::Tools::Base::Response.error_reason(result)).to eq(:not_found)
      end
    end

    context 'when group wikis are licensed' do
      # Gitaly wiki writes aren't rolled back between examples, so each example needs its own group.
      let(:licensed_group) { create(:group).tap { |licensed| licensed.add_developer(user) } }
      let(:wiki) { create(:group_wiki, group: licensed_group, user: user) }
      let(:wiki_page) do
        create(:wiki_page, wiki: wiki, title: 'group-history', content: "v1\n", message: 'initial group page').tap do
          # rubocop:disable Rails/SaveBang -- WikiPage#update is not an ActiveRecord method
          wiki.find_page('group-history').update(content: "v2\n", message: 'updated group page')
          # rubocop:enable Rails/SaveBang
        end
      end

      let(:params) { { slug: wiki_page.slug, group_id: licensed_group.full_path } }

      before do
        stub_licensed_features(group_wikis: true)
      end

      it 'returns the group wiki page versions newest first', :aggregate_failures do
        result = tool.execute

        expect(result[:isError]).to be(false)
        items = result[:structuredContent][:items]
        expect(items.pluck('message')).to eq(['updated group page', 'initial group page'])
        expect(items.first).to include(
          'sha' => be_present,
          'authored_date' => be_present,
          'author_name' => user.name,
          'author' => { 'username' => user.username }
        )
      end

      context 'when the wiki page does not exist' do
        let(:params) { { slug: 'home', group_id: licensed_group.full_path } }

        it_behaves_like 'a group wiki the user cannot access'
      end

      context 'when the user cannot read the wiki even though the group is licensed for it' do
        let(:licensed_group) { create(:group, :public, :wiki_private) }

        it_behaves_like 'a group wiki the user cannot access'
      end
    end

    context "when the group's plan does not include group wikis (e.g. trial or credit access)" do
      let(:unlicensed_group) { create(:group).tap { |unlicensed| unlicensed.add_developer(user) } }
      let(:params) { { slug: wiki_page.slug, group_id: unlicensed_group.full_path } }
      let(:wiki_page) do
        stub_licensed_features(group_wikis: true)
        create(:wiki_page, container: unlicensed_group)
      end

      before do
        wiki_page
        stub_licensed_features(group_wikis: false)
      end

      it_behaves_like 'a group wiki the user cannot access'
    end
  end
end
