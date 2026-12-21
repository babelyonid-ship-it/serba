# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::WorkItems::ResourceLabelEvents, feature_category: :portfolio_management do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private, reporters: user) }
  let_it_be(:label) { create(:group_label, group: group) }
  let_it_be(:epic) { create(:epic, group: group) }
  let_it_be(:work_item) { epic.work_item }
  let_it_be(:work_item_event) { create(:resource_label_event, issue: work_item, label: label) }
  let_it_be(:legacy_epic_event) { create(:resource_label_event, epic: epic, label: label) }

  let(:api_request_path) { "/groups/#{group.id}/-/work_items/#{work_item.iid}/resource_label_events" }

  before do
    stub_licensed_features(epics: true)
  end

  describe 'GET /groups/:id/-/work_items/:work_item_iid/resource_label_events' do
    it 'returns the events of the work item and of its legacy epic' do
      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to match([
        a_hash_including('id' => work_item_event.id, 'resource_type' => 'Issue', 'resource_id' => work_item.id),
        a_hash_including('id' => legacy_epic_event.id, 'resource_type' => 'Epic',
          'resource_id' => epic.id)
      ])
    end

    it_behaves_like 'a work item endpoint paginated by cursor'

    it_behaves_like 'a REST list endpoint without N+1 queries', skip_cached: false do
      let(:api_request) { -> { get api(api_request_path, user), params: { per_page: 100 } } }
      let(:add_record) do
        -> do
          create(:resource_label_event, issue: work_item, label: create(:group_label, group: group),
            user: create(:user))
          create(:resource_label_event, epic: epic, label: create(:group_label, group: group),
            user: create(:user))
        end
      end
    end

    it_behaves_like 'authorizing granular token permissions', :read_work_item do
      let(:boundary_object) { group }
      let(:request) do
        get api(api_request_path, personal_access_token: pat)
      end
    end

    it 'returns the legacy epic event on the single event route' do
      get api("#{api_request_path}/#{legacy_epic_event.id}", user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to include('id' => legacy_epic_event.id, 'resource_type' => 'Epic')
    end

    context 'without the epics license' do
      before do
        stub_licensed_features(epics: false)
      end

      it 'returns 404 when the work item is not readable' do
        get api(api_request_path, user)

        expect(response).to have_gitlab_http_status(:not_found)
      end
    end
  end

  describe 'GET /namespaces/:id/-/work_items/:work_item_iid/resource_label_events with a group path' do
    let(:api_request_path) do
      "/namespaces/#{CGI.escape(group.full_path)}/-/work_items/#{work_item.iid}/resource_label_events"
    end

    it 'returns the events of the work item and of its legacy epic' do
      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to eq([work_item_event.id, legacy_epic_event.id])
    end

    it 'returns the legacy epic event on the single event route' do
      get api("#{api_request_path}/#{legacy_epic_event.id}", user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to include('id' => legacy_epic_event.id, 'resource_type' => 'Epic')
    end
  end

  context 'with a custom type work item in a project' do
    let_it_be(:project) { create(:project, :private, group: group) }
    let_it_be(:custom_type) { create(:work_item_custom_type, namespace: group) }
    let_it_be(:custom_work_item) { create(:work_item, project: project, work_item_type: custom_type) }
    let_it_be(:custom_event) do
      create(:resource_label_event, issue: custom_work_item, label: create(:label, project: project))
    end

    before do
      stub_licensed_features(epics: true, configurable_work_item_types: true)
    end

    it 'returns its label events' do
      get api("/projects/#{project.id}/-/work_items/#{custom_work_item.iid}/resource_label_events", user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to eq([custom_event.id])
    end
  end
end
