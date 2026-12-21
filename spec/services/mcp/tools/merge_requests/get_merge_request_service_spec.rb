# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::MergeRequests::GetMergeRequestService, feature_category: :mcp_server do
  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :public) }
  let_it_be(:merge_request) { create(:merge_request, source_project: project, target_project: project) }

  let(:service) { described_class.new(name: 'get_merge_request') }

  before_all do
    project.add_developer(user)
  end

  before do
    service.set_cred(current_user: user)
  end

  describe 'class configuration' do
    it 'inherits from GraphqlService' do
      expect(described_class.superclass).to eq(Mcp::Tools::Base::GraphqlService)
    end

    it 'registers version 0.1.0' do
      expect(described_class.available_versions).to include('0.1.0')
    end

    it 'is read-only' do
      expect(described_class.version_metadata('0.1.0')[:annotations]).to eq({
        title: 'Get merge request',
        readOnlyHint: true,
        idempotentHint: true,
        openWorldHint: false
      })
    end
  end

  describe 'input schema' do
    it 'locks the full input schema for version 0.1.0' do
      expect(described_class.version_metadata('0.1.0')[:description]).to eq(
        'Get a merge request and optionally its diffs, commits, notes, pipelines, discussions, ' \
          'approvals, or conflicts. Omit `include` to get the base merge request metadata, including ' \
          'assignees. Responses with facets omit assignees. ' \
          'Use include: ["pipelines"] to list the merge request\'s pipelines, and list_pipelines to ' \
          'list pipelines of a project by ref or status. After accept_merge_request, call this and ' \
          'check state to confirm the merge finished.'
      )

      expect(described_class.version_metadata('0.1.0')[:input_schema]).to eq({
        type: 'object',
        required: [],
        properties: {
          url: {
            type: 'string',
            description: 'GitLab URL of the merge request. ' \
              'Provide this, or project_id and merge_request_iid.'
          },
          project_id: {
            type: 'string',
            description: 'ID or path of the project. Required if url is not provided.'
          },
          merge_request_iid: {
            type: 'integer',
            description: 'Internal ID of the merge request. Required if url is not provided.'
          },
          include: {
            type: 'array',
            description: 'Associated facets to fetch inline. You can request up to six in one call. ' \
              'notes and discussions return the same notes, as a list or as threads, so request one of them. ' \
              'diffs returns aggregate change ' \
              'stats and a per-file breakdown; set detail=full_patch for raw per-file patch ' \
              'text or detail=none for summary counts only. detail=full_patch must be requested with ' \
              'diffs alone. When the stored diff exceeds the diff size limits, diffsOverflow is true and ' \
              'system_instruction explains how to read the left-out files. conflicts returns raw conflict file ' \
              'content (Git conflict markers), only when the merge request cannot be merged and the caller can ' \
              'push to the source branch. diffs, notes, commits, pipelines, and discussions support pagination ' \
              '(diffs_*, notes_*, commits_*, pipelines_*, discussions_*); for the newest notes, use notes_last ' \
              'without notes_first or notes_after. ' \
              'approvals returns approved and approvedBy on every tier. approvalsRequired, approvalsLeft, and ' \
              'the rule breakdown in approvalState need GitLab Premium or Ultimate; otherwise ' \
              'these keys are present but zeroed or empty, not omitted.',
            items: {
              type: 'string',
              enum: %w[diffs commits notes pipelines discussions approvals conflicts]
            },
            maxItems: 6
          },
          detail: {
            type: 'string',
            description: 'Level of diff detail, applies only when diffs is in include. ' \
              'none: summary counts only; stats: per-file additions and deletions; ' \
              'full_patch: per-file patch text (raw diff), plus the per-file stats; ' \
              'it must be requested with diffs alone, not with other include facets. When the stored diff ' \
              'exceeds the diff size limits, diffsOverflow is true and system_instruction explains how to read ' \
              'the left-out files.',
            enum: %w[none stats full_patch]
          },
          diffs_after: {
            type: 'string',
            description: 'Cursor for forward pagination of files. ' \
              'Use pageInfo.endCursor from a previous response. ' \
              'Applies only when diffs is in include and detail is full_patch.'
          },
          diffs_first: {
            type: 'integer',
            description: 'Number of files to return after the cursor (forward pagination). Max 100. ' \
              'Applies only when diffs is in include and detail is full_patch.',
            minimum: 1,
            maximum: 100
          },
          notes_after: {
            type: 'string',
            description: 'Cursor for forward pagination of notes. ' \
              'Use pageInfo.endCursor from a previous response. Applies only when notes is in include.'
          },
          notes_first: {
            type: 'integer',
            description: 'Number of notes to return after the cursor (forward pagination). Max 100. ' \
              'Applies only when notes is in include.',
            minimum: 1,
            maximum: 100
          },
          notes_last: {
            type: 'integer',
            description: 'Number of notes to return before the cursor (backward pagination). Max 100. ' \
              'Applies only when notes is in include.',
            minimum: 1,
            maximum: 100
          },
          notes_before: {
            type: 'string',
            description: 'Cursor for backward pagination of notes. ' \
              'Use pageInfo.startCursor from a previous response. Applies only when notes is in include.'
          },
          commits_after: {
            type: 'string',
            description: 'Cursor for forward pagination of commits. ' \
              'Use pageInfo.endCursor from a previous response. Applies only when commits is in include.'
          },
          commits_first: {
            type: 'integer',
            description: 'Number of commits to return after the cursor (forward pagination). Max 100. ' \
              'Applies only when commits is in include.',
            minimum: 1,
            maximum: 100
          },
          pipelines_after: {
            type: 'string',
            description: 'Cursor for forward pagination of pipelines. ' \
              'Use pageInfo.endCursor from a previous response. Applies only when pipelines is in include.'
          },
          pipelines_first: {
            type: 'integer',
            description: 'Number of pipelines to return after the cursor (forward pagination). Max 100. ' \
              'Applies only when pipelines is in include.',
            minimum: 1,
            maximum: 100
          },
          discussions_after: {
            type: 'string',
            description: 'Cursor for forward pagination of discussions. ' \
              'Use pageInfo.endCursor from a previous response. Applies only when discussions is in include.'
          },
          discussions_first: {
            type: 'integer',
            description: 'Number of discussions to return after the cursor (forward pagination). Max 100. ' \
              'Applies only when discussions is in include.',
            minimum: 1,
            maximum: 100
          }
        }
      })
    end
  end

  describe '#execute' do
    let(:request) { Grape::Request.new(Rack::MockRequest.env_for('/api/v4/mcp')) }
    let(:params) do
      { arguments: { project_id: project.id.to_s, merge_request_iid: merge_request.iid } }
    end

    it 'retrieves the base merge request metadata', :aggregate_failures do
      result = service.execute(request: request, params: params)

      expect(result[:isError]).to be(false)
      expect(result[:structuredContent]).to include('iid' => merge_request.iid.to_s)
      expect(result[:structuredContent]).to have_key('title')
    end

    context 'with a private merge request that has assignees' do
      let_it_be(:merge_request) do
        private_project = create(:project, :private, developers: [user])

        create(:merge_request, :with_assignee, source_project: private_project)
      end

      let(:project) { merge_request.target_project }

      it 'returns assignees to a project member without include', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent].dig('assignees', 'nodes')).to contain_exactly(
          a_hash_including('username' => merge_request.author.username)
        )
      end

      it 'returns an access error without assignees to a non-member', :aggregate_failures do
        service.set_cred(current_user: create(:user))

        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include("Project '#{project.id}' not found or inaccessible")
        expect(result[:structuredContent]).to be_empty
      end
    end

    it 'instantiates the tool with the resolved version and arguments' do
      expect(Mcp::Tools::MergeRequests::GetMergeRequestTool).to receive(:new).with(
        current_user: user,
        params: params[:arguments],
        version: '0.1.0',
        access_token: nil,
        request: request
      ).and_call_original

      service.execute(request: request, params: params)
    end

    context 'when paginating notes' do
      let_it_be(:old_note) do
        create(:note_on_merge_request, noteable: merge_request, project: project,
          author: user, note: 'first note', created_at: 3.minutes.ago)
      end

      let_it_be(:new_note) do
        create(:note_on_merge_request, noteable: merge_request, project: project,
          author: user, note: 'second note', created_at: 2.minutes.ago)
      end

      let(:arguments) { params[:arguments].merge(include: ['notes']) }

      it 'prefers forward pagination when both page sizes are supplied', :aggregate_failures do
        result = service.execute(
          request: request, params: { arguments: arguments.merge(notes_first: 1, notes_last: 1) }
        )

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent].dig('notes', 'nodes').pluck('body')).to eq(['first note'])
        expect(result[:structuredContent].dig('notes', 'pageInfo', 'hasNextPage')).to be(true)
      end

      it 'prefers the forward cursor when all pagination parameters are supplied', :aggregate_failures do
        first_page = service.execute(request: request, params: { arguments: arguments.merge(notes_first: 1) })
        cursor = first_page[:structuredContent].dig('notes', 'pageInfo', 'endCursor')

        result = service.execute(request: request, params: {
          arguments: arguments.merge(notes_first: 1, notes_last: 1, notes_after: cursor, notes_before: cursor)
        })

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent].dig('notes', 'nodes').pluck('body')).to eq(['second note'])
      end

      it 'continues backward with only the before cursor', :aggregate_failures do
        last_page = service.execute(request: request, params: { arguments: arguments.merge(notes_last: 1) })
        cursor = last_page[:structuredContent].dig('notes', 'pageInfo', 'startCursor')

        result = service.execute(request: request, params: { arguments: arguments.merge(notes_before: cursor) })

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent].dig('notes', 'nodes').pluck('body')).to eq(['first note'])
      end
    end

    context 'when paginating discussions' do
      let_it_be(:first_note) do
        create(:note_on_merge_request, noteable: merge_request, project: project,
          note: 'first note', created_at: 3.minutes.ago)
      end

      let_it_be(:review_thread) do
        create(:discussion_note_on_merge_request, noteable: merge_request, project: project,
          note: 'unresolved review', created_at: 2.minutes.ago)
      end

      it 'returns an unresolved thread on the next page', :aggregate_failures do
        arguments = params[:arguments].merge(include: ['discussions'], discussions_first: 1)
        first_page = service.execute(request: request, params: { arguments: arguments })
        expect(first_page[:isError]).to be(false), first_page[:content].inspect
        page_info = first_page[:structuredContent].dig('discussions', 'pageInfo')

        expect(page_info['hasNextPage']).to be(true)

        second_page = service.execute(request: request, params: {
          arguments: arguments.merge(discussions_after: page_info['endCursor'])
        })
        discussions = second_page[:structuredContent]['discussions']

        expect(second_page[:isError]).to be(false)
        expect(discussions['nodes']).to contain_exactly(a_hash_including(
          'resolved' => false, 'notes' => a_hash_including('nodes' => [a_hash_including('body' => review_thread.note)])
        ))
        expect(discussions['pageInfo']['hasNextPage']).to be(false)
      end
    end

    context 'when include is sent as nil, an empty string, or an empty array' do
      it 'treats it as omitted and returns the base merge request', :aggregate_failures do
        [nil, '', []].each do |value|
          arguments = params[:arguments].merge(include: value)
          result = service.execute(request: request, params: { arguments: arguments })

          expect(result[:isError]).to be(false)
          expect(result[:structuredContent]).not_to have_key('commits')
          expect(result[:structuredContent]).to include('assignees' => { 'nodes' => [] })
        end
      end
    end

    context 'when include requests more than one facet' do
      it 'returns every requested facet', :aggregate_failures do
        arguments = params[:arguments].merge(include: %w[diffs commits notes pipelines discussions approvals])
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent]).to have_key('notes')
        expect(result[:structuredContent]).to have_key('commits')
      end
    end

    context 'when include has more than six items' do
      it 'returns a validation error naming the limit', :aggregate_failures do
        arguments = params[:arguments].merge(include: %w[diffs] * 7)
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('include cannot contain more than 6 items')
      end
    end

    context 'when detail is full_patch and include has other facets' do
      it 'returns a validation error', :aggregate_failures do
        arguments = params[:arguments].merge(include: %w[diffs notes], detail: 'full_patch')
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('detail=full_patch cannot be combined with other include')
      end
    end

    context 'when include has all seven facets' do
      it 'returns a validation error', :aggregate_failures do
        arguments = params[:arguments].merge(include: %w[diffs commits notes pipelines discussions approvals conflicts])
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('include cannot contain more than 6 items')
      end
    end

    context 'when include has only notes and discussions' do
      it 'returns both facets', :aggregate_failures do
        arguments = params[:arguments].merge(include: %w[notes discussions])
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(false)
        expect(result[:structuredContent]).to have_key('notes')
        expect(result[:structuredContent]).to have_key('discussions')
      end
    end

    context 'when include contains an unknown facet' do
      it 'returns a validation error listing the valid facets', :aggregate_failures do
        arguments = params[:arguments].merge(include: ['nope'])
        result = service.execute(request: request, params: { arguments: arguments })

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('diffs, commits, notes, pipelines, discussions')
      end
    end

    context 'when current_user is not set' do
      before do
        service.set_cred(current_user: nil)
      end

      it 'returns an error response', :aggregate_failures do
        result = service.execute(request: request, params: params)

        expect(result[:isError]).to be(true)
        expect(result[:content].first[:text]).to include('current_user is not set')
      end
    end
  end

  describe '#governed_containers' do
    def governed(arguments)
      service.governed_containers(arguments.with_indifferent_access).containers
    end

    it 'governs by the merge request project' do
      expect(governed(project_id: project.id.to_s, merge_request_iid: merge_request.iid)).to contain_exactly(project)
    end

    it 'governs by the project a merge request url names' do
      expect(governed(url: Gitlab::UrlBuilder.build(merge_request))).to contain_exactly(project)
    end

    it 'governs nothing for a project that does not exist, so the tool answers for itself' do
      expect(governed(project_id: 'no-group/no-project', merge_request_iid: merge_request.iid)).to be_empty
    end

    it 'governs nothing for a url that is not a string, so schema validation answers' do
      expect(governed(url: 123)).to be_empty
    end
  end
end
