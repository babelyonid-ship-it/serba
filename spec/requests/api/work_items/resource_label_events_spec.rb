# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::WorkItems::ResourceLabelEvents, feature_category: :team_planning do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, :private) }
  let_it_be(:project) { create(:project, :private, group: group, reporters: user) }
  let_it_be(:work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:project_label) { create(:label, project: project) }
  let_it_be(:group_label) { create(:group_label, group: group) }
  let_it_be(:hidden_group) { create(:group, :private) }
  let_it_be(:hidden_label) { create(:group_label, group: hidden_group) }

  let_it_be(:added_event) { create(:resource_label_event, issue: work_item, label: project_label, action: :add) }
  let_it_be(:hidden_event) { create(:resource_label_event, issue: work_item, label: hidden_label, action: :add) }
  let_it_be(:group_label_event) { create(:resource_label_event, issue: work_item, label: group_label, action: :add) }
  let_it_be(:removed_event) do
    create(:resource_label_event, issue: work_item, label: project_label, action: :remove, user: create(:user))
  end

  let_it_be(:other_work_item) { create(:work_item, :issue, project: project) }
  let_it_be(:other_event) { create(:resource_label_event, issue: other_work_item, label: project_label) }

  let(:readable_ids) { [added_event.id, group_label_event.id, removed_event.id] }

  before do
    stub_feature_flags(work_item_rest_api: user)
  end

  it_behaves_like 'work item list routes declaring cursor pagination', 'resource_label_events'

  shared_examples 'label events endpoint' do
    it 'returns the readable label events of the work item in id order' do
      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to eq(readable_ids)
      expect(json_response.first).to include(
        'id' => added_event.id,
        'action' => 'add',
        'resource_type' => 'Issue',
        'resource_id' => work_item.id,
        'user' => a_hash_including('id' => added_event.user_id),
        'label' => a_hash_including('id' => project_label.id, 'name' => project_label.title),
        'created_at' => added_event.created_at.iso8601(3)
      )
    end

    it 'keeps id order when another order is requested' do
      get api(api_request_path, user), params: { order_by: 'created_at', sort: 'desc' }

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to eq(readable_ids)
    end

    it 'returns 404 when the work item does not exist' do
      get api(work_item_path_with_iid(api_request_path, from: work_item.iid), user)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns not_found when the feature flag is disabled' do
      stub_feature_flags(work_item_rest_api: false)

      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:not_found)
    end

    context 'when every event is readable' do
      before_all do
        hidden_group.add_reporter(user)
      end

      it_behaves_like 'a work item endpoint paginated by cursor'
    end

    it_behaves_like 'a work item endpoint keeping the cursor on a short page' do
      let(:unreadable_record_id) { hidden_event.id }
    end

    it_behaves_like 'a REST list endpoint without N+1 queries', skip_cached: false do
      let(:api_request) { -> { get api(api_request_path, user), params: { per_page: 100 } } }
      let(:add_record) do
        -> do
          create(:resource_label_event, issue: work_item, label: create(:label, project: project), user: create(:user))
          create(:resource_label_event, issue: work_item, label: create(:group_label, group: group),
            user: create(:user))
        end
      end
    end
  end

  shared_examples 'label event endpoint' do
    it 'returns the label event' do
      get api(event_path(added_event), user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response).to include('id' => added_event.id, 'resource_id' => work_item.id)
    end

    it 'returns 404 for an event the user cannot read' do
      get api(event_path(hidden_event), user)

      expect(response).to have_gitlab_http_status(:not_found)
      expect(json_response['message']).to eq('404 ResourceLabelEvent Not Found')
    end

    it 'returns 404 for an event of another work item' do
      get api(event_path(other_event), user)

      expect(response).to have_gitlab_http_status(:not_found)
      expect(json_response['message']).to eq('404 ResourceLabelEvent Not Found')
    end

    it 'returns 400 for a non-integer event id' do
      get api("#{api_request_path}/abc", user)

      expect(response).to have_gitlab_http_status(:bad_request)
    end

    it 'returns not_found when the feature flag is disabled' do
      stub_feature_flags(work_item_rest_api: false)

      get api(event_path(added_event), user)

      expect(response).to have_gitlab_http_status(:not_found)
    end
  end

  def event_path(event)
    "#{api_request_path}/#{event.id}"
  end

  describe 'GET /projects/:id/-/work_items/:work_item_iid/resource_label_events' do
    let(:api_request_path) { "/projects/#{project.id}/-/work_items/#{work_item.iid}/resource_label_events" }

    it_behaves_like 'label events endpoint'
    it_behaves_like 'label event endpoint'

    it_behaves_like 'authorizing granular token permissions', :read_work_item do
      let(:boundary_object) { project }
      let(:request) do
        get api(api_request_path, personal_access_token: pat)
      end
    end

    it_behaves_like 'allows access with the ai_workflows scope' do
      let(:api_request) { get api(api_request_path, oauth_access_token: oauth_token) }

      it 'returns the label events' do
        api_request

        expect(response).to have_gitlab_http_status(:ok)
        expect(json_response.pluck('id')).to eq(readable_ids)
      end
    end

    it 'pages past the offset cursor limit' do
      stub_const('Gitlab::Pagination::OffsetCursorPagination::MAX_OFFSET', 1)
      ids = []
      cursor = nil

      loop do
        get api(api_request_path, user), params: { per_page: 1, cursor: cursor }.compact

        expect(response).to have_gitlab_http_status(:ok)
        ids.concat(json_response.pluck('id'))
        cursor = response.headers['X-Next-Cursor']
        break if cursor.nil? || ids.size > 10
      end

      expect(ids).to eq(readable_ids)
    end

    it 'returns not_found when the user cannot read the work item' do
      get api(api_request_path, create(:user))

      expect(response).to have_gitlab_http_status(:not_found)
    end

    it 'returns the hidden label event to a user who can read its label' do
      hidden_group.add_reporter(user)

      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to eq([added_event.id, hidden_event.id, group_label_event.id, removed_event.id])
    end

    context 'when the label or the user was deleted' do
      let_it_be(:work_item) { create(:work_item, :issue, project: project) }
      let_it_be(:deleted_label_event) do
        event = create(:resource_label_event, issue: work_item, label: project_label)
        event.update_column(:label_id, nil)
        event
      end

      let_it_be(:deleted_user_event) do
        event = create(:resource_label_event, issue: work_item, label: project_label)
        event.update_column(:user_id, nil)
        event
      end

      it 'returns the events with a null label or user' do
        get api(api_request_path, user)

        expect(json_response).to contain_exactly(
          a_hash_including('id' => deleted_label_event.id, 'label' => nil),
          a_hash_including('id' => deleted_user_event.id, 'user' => nil)
        )
      end
    end

    it 'returns imported events' do
      imported_event = create(:resource_label_event, issue: work_item, label: project_label, imported_from: :github)

      get api(api_request_path, user)

      expect(response).to have_gitlab_http_status(:ok)
      expect(json_response.pluck('id')).to include(imported_event.id)
    end
  end

  describe 'GET /namespaces/:id/-/work_items/:work_item_iid/resource_label_events' do
    let(:api_request_path) do
      "/namespaces/#{CGI.escape(project.project_namespace.full_path)}/-/work_items/#{work_item.iid}" \
        '/resource_label_events'
    end

    it_behaves_like 'label events endpoint'
    it_behaves_like 'label event endpoint'

    it_behaves_like 'authorizing granular token permissions', :read_work_item do
      let(:boundary_object) { project }
      let(:request) do
        get api(api_request_path, personal_access_token: pat)
      end
    end
  end
end
