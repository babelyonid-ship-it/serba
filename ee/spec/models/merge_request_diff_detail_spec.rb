# frozen_string_literal: true

require 'spec_helper'

RSpec.describe MergeRequestDiffDetail, feature_category: :geo_replication do
  context 'with loose foreign key on merge_request_diff_details.project_id' do
    it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
      let_it_be(:parent) { create(:project) }
      let_it_be(:model) { create(:merge_request_diff_detail, project_id: parent.id) }
    end
  end
end
