# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Import::Offline::Common::Pipelines::WikiPipeline, feature_category: :importers do
  let_it_be(:user) { create(:user) }
  let_it_be_with_reload(:bulk_import) { create(:bulk_import, :with_offline_configuration, user: user) }
  let_it_be(:source_wiki) do
    create(:group_wiki, :empty_repo).tap { |wiki| create(:wiki_page, wiki: wiki, title: 'home') }
  end

  let(:portable) { create(:group) }
  let(:entity) do
    create(
      :bulk_import_entity,
      :group_entity,
      bulk_import: bulk_import,
      group: portable,
      source_full_path: 'source/full/path',
      destination_namespace: portable.full_path
    )
  end

  let(:tracked_wiki_repository) { portable.reload.group_wiki_repository }

  it_behaves_like 'offline wiki pipeline imports a wiki for an entity'
end
