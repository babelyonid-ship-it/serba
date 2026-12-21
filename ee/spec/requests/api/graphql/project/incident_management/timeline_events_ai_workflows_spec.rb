# frozen_string_literal: true

require 'spec_helper'

# Only EE adds :ai_workflows to the scopes accepted for GraphQL requests
# (ee/lib/ee/gitlab/auth/request_authenticator.rb), so this cannot live in the CE spec.
RSpec.describe 'getting incident timeline events with an ai_workflows token', :aggregate_failures,
  feature_category: :incident_management do
  include GraphqlHelpers

  let_it_be(:project) { create(:project, :private) }
  let_it_be(:user) { create(:user, developer_of: project) }
  let_it_be(:incident) { create(:incident, project: project) }

  let_it_be(:timeline_event) do
    create(:incident_management_timeline_event, incident: incident, project: project)
  end

  let_it_be(:api_token) { create(:oauth_access_token, user: user, scopes: [:api]) }
  let_it_be(:ai_workflows_token) { create(:oauth_access_token, user: user, scopes: [:ai_workflows]) }

  let(:event_fields) { 'id note occurredAt updatedAt' }

  let(:list_query) do
    graphql_query_for(
      'project',
      { 'fullPath' => project.full_path },
      query_graphql_field(
        'incidentManagementTimelineEvents',
        { incident_id: incident.to_global_id.to_s },
        "nodes { #{event_fields} }"
      )
    )
  end

  let(:single_query) do
    graphql_query_for(
      'project',
      { 'fullPath' => project.full_path },
      query_graphql_field(
        'incidentManagementTimelineEvent',
        { incident_id: incident.to_global_id.to_s, id: timeline_event.to_global_id.to_s },
        event_fields
      )
    )
  end

  before do
    stub_feature_flags(hide_incident_management_features: false)
  end

  context 'with an api scoped token (control)' do
    it 'returns the timeline events, so the query itself is valid' do
      post_graphql(list_query, token: { oauth_access_token: api_token })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes))
        .to contain_exactly(a_hash_including('id' => timeline_event.to_global_id.to_s))
    end

    context 'when the event has tags' do
      let_it_be(:tag) { create(:incident_management_timeline_event_tag, project: project, name: 'Root cause') }

      let_it_be(:tag_link) do
        create(:incident_management_timeline_event_tag_link,
          timeline_event: timeline_event, timeline_event_tag: tag)
      end

      let(:event_fields) { 'id timelineEventTags { nodes { id name } }' }

      it 'returns the tags of the timeline event' do
        post_graphql(list_query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes, :timeline_event_tags, :nodes))
          .to contain_exactly(a_hash_including('name' => 'Root cause'))
      end
    end

    context 'when listing the timeline event tags of the project' do
      let_it_be(:project_tag) { create(:incident_management_timeline_event_tag, project: project, name: 'Detection') }

      let(:tags_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          'incidentManagementTimelineEventTags { id name }'
        )
      end

      it 'returns the tags of the project' do
        post_graphql(tags_query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event_tags))
          .to include(a_hash_including('name' => 'Detection'))
      end
    end
  end

  context 'with a token that only carries the ai_workflows scope' do
    it 'returns the timeline events of an incident' do
      post_graphql(list_query, token: { oauth_access_token: ai_workflows_token })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes))
        .to contain_exactly(a_hash_including(
          'id' => timeline_event.to_global_id.to_s,
          'note' => timeline_event.note
        ))
    end

    it 'returns a single timeline event' do
      post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

      expect_graphql_errors_to_be_empty
      expect(graphql_data_at(:project, :incident_management_timeline_event))
        .to include('id' => timeline_event.to_global_id.to_s, 'note' => timeline_event.note)
    end

    context 'when the event has an updater and a promoted note' do
      let_it_be(:updater) { create(:user) }
      let_it_be(:promoted_note) { create(:note, project: project, noteable: incident) }

      let_it_be(:detailed_event) do
        create(:incident_management_timeline_event, incident: incident, project: project,
          updated_by_user: updater, promoted_from_note: promoted_note)
      end

      let(:event_fields) do
        <<~FIELDS
          id note noteHtml action editable occurredAt createdAt updatedAt
          author { username }
          updatedByUser { username }
          promotedFromNote { body }
        FIELDS
      end

      let(:single_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvent',
            { incident_id: incident.to_global_id.to_s, id: detailed_event.to_global_id.to_s },
            event_fields
          )
        )
      end

      it 'returns every field that declares the scope, including the nested user and note' do
        post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event)).to include(
          'id' => detailed_event.to_global_id.to_s,
          'note' => detailed_event.note,
          'noteHtml' => a_string_including(detailed_event.note),
          'action' => detailed_event.action,
          'editable' => true,
          'occurredAt' => detailed_event.occurred_at.iso8601,
          'createdAt' => detailed_event.created_at.iso8601,
          'updatedAt' => detailed_event.updated_at.iso8601,
          'author' => { 'username' => detailed_event.author.username },
          'updatedByUser' => { 'username' => updater.username },
          'promotedFromNote' => { 'body' => promoted_note.note }
        )
      end
    end

    context 'when the event has tags' do
      let_it_be(:tag) { create(:incident_management_timeline_event_tag, project: project, name: 'Root cause') }

      let_it_be(:tag_link) do
        create(:incident_management_timeline_event_tag_link,
          timeline_event: timeline_event, timeline_event_tag: tag)
      end

      let(:event_fields) { 'id timelineEventTags { nodes { id name } }' }

      it 'returns the tags of the timeline event' do
        post_graphql(list_query, token: { oauth_access_token: ai_workflows_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes))
          .to contain_exactly(a_hash_including(
            'id' => timeline_event.to_global_id.to_s,
            'timelineEventTags' => { 'nodes' => [{ 'id' => tag.to_global_id.to_s, 'name' => 'Root cause' }] }
          ))
      end
    end

    context 'when listing the timeline event tags of the project' do
      let_it_be(:project_tag) { create(:incident_management_timeline_event_tag, project: project, name: 'Detection') }

      let(:tags_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          'incidentManagementTimelineEventTags { id name }'
        )
      end

      it 'returns the tags of the project' do
        post_graphql(tags_query, token: { oauth_access_token: ai_workflows_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event_tags))
          .to include(a_hash_including('id' => project_tag.to_global_id.to_s, 'name' => 'Detection'))
      end
    end

    context 'when the event selects its incident' do
      let_it_be(:detailed_incident) do
        create(:incident, project: project, title: 'Database failover', description: 'Primary became unreachable')
      end

      let_it_be(:detailed_event) do
        create(:incident_management_timeline_event, incident: detailed_incident, project: project)
      end

      let(:event_fields) do
        'id incident { id iid state severity reference webPath webUrl }'
      end

      let(:single_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvent',
            { incident_id: detailed_incident.to_global_id.to_s, id: detailed_event.to_global_id.to_s },
            event_fields
          )
        )
      end

      it 'returns the incident fields that declare the scope' do
        post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event, :incident)).to include(
          'id' => detailed_incident.to_global_id.to_s,
          'iid' => detailed_incident.iid.to_s,
          'state' => 'opened',
          'severity' => 'UNKNOWN',
          'reference' => detailed_incident.to_reference,
          'webPath' => Gitlab::UrlBuilder.build(detailed_incident, only_path: true),
          'webUrl' => Gitlab::UrlBuilder.build(detailed_incident)
        )
      end

      it 'does not return the description, which does not declare the scope' do
        query = single_query.sub('severity', 'severity description')

        post_graphql(query, token: { oauth_access_token: ai_workflows_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event, :incident))
          .to include('state' => 'opened', 'description' => nil)
      end

      it 'returns an error and drops the timeline event when selecting the required title' do
        query = single_query.sub('severity', 'severity title')

        post_graphql(query, token: { oauth_access_token: ai_workflows_token })

        expect(graphql_errors).to include(a_hash_including('message' => a_string_including('Issue.title')))
        expect(graphql_data_at(:project, :incident_management_timeline_event)).to be_nil
      end

      it 'returns the title and description with an api scoped token (control)' do
        query = single_query.sub('severity', 'severity title description')

        post_graphql(query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event, :incident))
          .to include('title' => 'Database failover', 'description' => 'Primary became unreachable')
      end

      it 'returns the same incident with an api scoped token (control)' do
        post_graphql(single_query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event, :incident))
          .to include('id' => detailed_incident.to_global_id.to_s, 'state' => 'opened')
      end
    end

    context 'when the event selects an incident field that does not declare the scope' do
      let_it_be(:escalated_incident) { create(:incident, :with_escalation_status, project: project) }

      let_it_be(:escalated_event) do
        create(:incident_management_timeline_event, incident: escalated_incident, project: project)
      end

      let(:single_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvent',
            { incident_id: escalated_incident.to_global_id.to_s, id: escalated_event.to_global_id.to_s },
            event_fields
          )
        )
      end

      context 'when the field is nullable' do
        let(:event_fields) { 'id incident { id escalationStatus }' }

        it 'resolves the unscoped field to null while scoped fields on the same incident resolve' do
          post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :incident_management_timeline_event, :incident)).to include(
            'id' => escalated_incident.to_global_id.to_s, 'escalationStatus' => nil)
        end

        it 'returns a value for the same field with an api scoped token (control)' do
          post_graphql(single_query, token: { oauth_access_token: api_token })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :incident_management_timeline_event, :incident, :escalation_status))
            .to be_present
        end
      end

      context 'when the field is required' do
        let(:event_fields) { 'id incident { id timelogs { count } }' }

        it 'returns an error and drops the whole timeline event' do
          post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

          expect(graphql_errors).to include(a_hash_including('message' => a_string_including('Issue.timelogs')))
          expect(graphql_data_at(:project, :incident_management_timeline_event)).to be_nil
        end

        it 'returns the incident with an api scoped token (control)' do
          post_graphql(single_query, token: { oauth_access_token: api_token })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :incident_management_timeline_event, :incident, :timelogs, :count)).to eq(0)
        end
      end
    end

    context 'when the event selects the to-dos of its incident' do
      let_it_be(:todo_author) { create(:user) }
      let_it_be(:todo) do
        create(:todo, :pending, user: user, project: project, target: incident, author: todo_author)
      end

      let(:event_fields) { 'id incident { id currentUserTodos { nodes { id } } }' }

      it 'does not let a flow token read the to-dos of the requesting user' do
        post_graphql(single_query, token: { oauth_access_token: ai_workflows_token })

        expect(graphql_errors).to include(a_hash_including(
          'message' => a_string_including('Issue.currentUserTodos')))
        expect(graphql_data_at(:project, :incident_management_timeline_event)).to be_nil
      end

      it 'still returns the to-dos to an api scoped token (control)' do
        post_graphql(single_query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_event, :incident, :current_user_todos, :nodes))
          .to contain_exactly(a_hash_including('id' => todo.to_global_id.to_s))
      end

      it 'does not let a flow token read them through the list of timeline events either' do
        post_graphql(list_query, token: { oauth_access_token: ai_workflows_token })

        expect(graphql_errors).to include(a_hash_including(
          'message' => a_string_including('Issue.currentUserTodos')))
        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes)).to all(be_nil)
      end

      it 'still returns them through the list of timeline events to an api scoped token (control)' do
        post_graphql(list_query, token: { oauth_access_token: api_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes, :incident,
          :current_user_todos, :nodes)).to contain_exactly(a_hash_including('id' => todo.to_global_id.to_s))
      end
    end

    context 'when the user is a guest of the project' do
      let_it_be(:guest) { create(:user, guest_of: project) }
      let_it_be(:guest_token) { create(:oauth_access_token, user: guest, scopes: [:ai_workflows]) }
      let_it_be(:confidential_incident) { create(:incident, :confidential, project: project) }

      let_it_be(:confidential_event) do
        create(:incident_management_timeline_event, incident: confidential_incident, project: project)
      end

      let(:list_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvents',
            { incident_id: confidential_incident.to_global_id.to_s },
            "nodes { #{event_fields} }"
          )
        )
      end

      it 'does not return the timeline events of a confidential incident' do
        post_graphql(list_query, token: { oauth_access_token: guest_token })

        expect_graphql_errors_to_be_empty
        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes)).to eq([])
      end

      it 'returns the timeline events of a non-confidential incident to the same user' do
        query = graphql_query_for(
          'project',
          { 'fullPath' => project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvents',
            { incident_id: incident.to_global_id.to_s },
            "nodes { #{event_fields} }"
          )
        )

        post_graphql(query, token: { oauth_access_token: guest_token })

        expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes))
          .to contain_exactly(a_hash_including('id' => timeline_event.to_global_id.to_s))
      end

      context 'when the event selects its incident' do
        let(:event_fields) { 'id incident { id state }' }

        it 'returns the incident to the guest' do
          query = graphql_query_for(
            'project',
            { 'fullPath' => project.full_path },
            query_graphql_field(
              'incidentManagementTimelineEvents',
              { incident_id: incident.to_global_id.to_s },
              "nodes { #{event_fields} }"
            )
          )

          post_graphql(query, token: { oauth_access_token: guest_token })

          expect_graphql_errors_to_be_empty
          expect(graphql_data_at(:project, :incident_management_timeline_events, :nodes))
            .to contain_exactly(a_hash_including(
              'id' => timeline_event.to_global_id.to_s,
              'incident' => { 'id' => incident.to_global_id.to_s, 'state' => 'opened' }
            ))
        end
      end
    end

    context 'when the user cannot access the project' do
      let_it_be(:other_project) { create(:project, :private) }
      let_it_be(:other_incident) { create(:incident, project: other_project) }

      let_it_be(:other_timeline_event) do
        create(:incident_management_timeline_event, incident: other_incident, project: other_project)
      end

      let(:list_query) do
        graphql_query_for(
          'project',
          { 'fullPath' => other_project.full_path },
          query_graphql_field(
            'incidentManagementTimelineEvents',
            { incident_id: other_incident.to_global_id.to_s },
            "nodes { #{event_fields} }"
          )
        )
      end

      it 'does not return the project or its timeline events' do
        post_graphql(list_query, token: { oauth_access_token: ai_workflows_token })

        expect(graphql_data_at(:project)).to be_nil
      end

      it 'returns the same result as an api scoped token, so the scope adds no access' do
        post_graphql(list_query, token: { oauth_access_token: api_token })

        expect(graphql_data_at(:project)).to be_nil
      end
    end
  end
end
