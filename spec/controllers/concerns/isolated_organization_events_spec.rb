# frozen_string_literal: true

require 'spec_helper'

RSpec.describe IsolatedOrganizationEvents, feature_category: :user_profile do
  let_it_be_with_reload(:organization) { create(:organization) }
  let_it_be(:other_organization) { create(:organization) }
  let_it_be(:author) { create(:user) }

  let_it_be(:project_event) do
    create(:event, :created, project: create(:project, organization: organization), author: author)
  end

  let_it_be(:other_project_event) do
    create(:event, :created, project: create(:project, organization: other_organization), author: author)
  end

  let_it_be(:group_event) do
    create(:event, :created, group: create(:group, organization: organization), project: nil, author: author)
  end

  let_it_be(:other_group_event) do
    create(:event, :created, group: create(:group, organization: other_organization), project: nil, author: author)
  end

  let_it_be(:personal_namespace_event) do
    create(:event, :joined, project: nil, group: nil,
      personal_namespace: create(:user, :with_namespace, organization: organization).namespace, author: author)
  end

  let_it_be(:other_personal_namespace_event) do
    create(:event, :joined, project: nil, group: nil,
      personal_namespace: create(:user, :with_namespace, organization: other_organization).namespace, author: author)
  end

  let(:controller) { Class.new { include IsolatedOrganizationEvents }.new }
  let(:current_organization) { organization }
  let(:events) { Event.where(author: author).order(:id) }

  subject(:filtered_events) { controller.send(:events_in_isolated_organization, events) }

  context 'when the current organization is isolated' do
    include_context 'with an isolated current organization'

    it 'keeps only project, group and personal namespace events of the organization' do
      expect(filtered_events).to eq([project_event, group_event, personal_namespace_event])
    end

    it 'loads the projects, groups and personal namespaces once' do
      control = ActiveRecord::QueryRecorder.new { controller.send(:events_in_isolated_organization, events.to_a) }

      create(:event, :created, project: create(:project, organization: organization), author: author)
      create(:event, :created, group: create(:group, organization: other_organization), project: nil, author: author)

      expect { controller.send(:events_in_isolated_organization, events.to_a) }.not_to exceed_query_limit(control)
    end
  end

  context 'when the current organization is not isolated' do
    before do
      stub_current_data_context(organization: organization)
    end

    it 'returns the events unchanged' do
      expect(filtered_events).to be(events)
    end
  end
end
