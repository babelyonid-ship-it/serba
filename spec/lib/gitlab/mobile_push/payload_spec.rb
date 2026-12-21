# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::MobilePush::Payload, feature_category: :mobile do
  include MobilePushHelpers
  using RSpec::Parameterized::TableSyntax

  let_it_be(:user) { create(:user) }
  let_it_be(:author) { create(:user, name: 'Jane Doe') }
  let_it_be(:project) { create(:project) }
  let_it_be(:issue) { create(:issue, project: project, title: 'Fix the frobnicator') }

  let(:todo) { create(:todo, user: user, author: author, project: project, target: issue) }

  subject(:payload) { described_class.new(todo, mode: :full) }

  describe '#title' do
    it 'uses the target title' do
      expect(payload.title).to eq('Fix the frobnicator')
    end

    context 'when the target has no title' do
      before do
        allow(issue).to receive(:title).and_return(nil)
        allow(todo).to receive(:target).and_return(issue)
      end

      it 'falls back to the target reference' do
        expect(payload.title).to eq("##{issue.iid}")
      end
    end
  end

  describe '#subtitle' do
    it 'combines the full path and the reference' do
      expect(payload.subtitle).to eq("#{project.full_path} · ##{issue.iid}")
    end
  end

  describe '#body' do
    it 'combines the author name and the action phrase' do
      expect(payload.body).to eq('Jane Doe assigned you.')
    end

    context 'when the action phrase is a standalone sentence' do
      let(:todo) { create(:todo, :build_failed, user: user, author: author, project: project) }

      it 'omits the author, mirroring the app' do
        expect(payload.body).to eq('The pipeline failed.')
      end
    end

    context 'when the merge request cannot be merged' do
      let_it_be(:merge_request) { create(:merge_request, source_project: project) }

      let(:note) { nil }
      let(:todo) do
        create(:todo, :unmergeable, user: user, author: user, project: project, target: merge_request, note: note)
      end

      it 'says it has conflicts, without the author' do
        expect(payload.body).to eq('Can no longer be merged because of conflicts.')
      end

      where(:note_action, :body) do
        'auto_merge_aborted_target_branch_updated' |
          'The automatic merge was canceled because the target branch was updated.'
        'auto_merge_aborted_target_branch_merged' |
          'The automatic merge was canceled because the target branch was merged.'
        'auto_merge_aborted_source_branch_updated' |
          'The automatic merge was canceled because the source branch was updated.'
      end

      with_them do
        let(:note) do
          create(:note, :system, project: project, noteable: merge_request).tap do |n|
            create(:system_note_metadata, note: n, action: note_action)
          end
        end

        it 'says why the automatic merge was canceled' do
          expect(payload.body).to eq(body)
        end

        it 'seals the same sentence for the notification service extension' do
          expect(payload.send(:plaintext_for_extension)[:body]).to eq(body)
        end
      end

      context 'when the linked note has another action' do
        let(:note) do
          create(:note, :system, project: project, noteable: merge_request).tap do |n|
            create(:system_note_metadata, note: n, action: 'merge')
          end
        end

        it 'says it has conflicts' do
          expect(payload.body).to eq('Can no longer be merged because of conflicts.')
        end
      end
    end

    context 'when the action has no curated phrase' do
      before do
        allow(todo).to receive(:action_name).and_return(:frobnicated_widget)
      end

      it 'humanizes the action name like the app fallback' do
        expect(payload.body).to eq('Jane Doe frobnicated widget.')
      end
    end

    context 'when a review was submitted' do
      let_it_be(:merge_request) { create(:merge_request, source_project: project) }

      it 'names an approval' do
        todo = create(:todo, :review_approved, user: user, author: author, project: project, target: merge_request)

        expect(described_class.new(todo, mode: :full).body).to eq('Jane Doe approved your merge request.')
      end

      it 'names a change request' do
        todo = create(:todo, :review_changes_requested, user: user, author: author, project: project,
          target: merge_request)

        expect(described_class.new(todo, mode: :full).body).to eq('Jane Doe requested changes to your merge request.')
      end

      it 'keeps the generic phrase for a plain review' do
        todo = create(:todo, :review_submitted, user: user, author: author, project: project, target: merge_request)

        expect(described_class.new(todo, mode: :full).body).to eq('Jane Doe reviewed your merge request.')
      end
    end
  end

  describe '#badge' do
    it 'is the pending to-do count of the recipient' do
      todo

      expect(payload.badge).to eq(1)
    end
  end

  describe '#thread_id' do
    it 'is the full path plus the reference' do
      expect(payload.thread_id).to eq("#{project.full_path}##{issue.iid}")
    end
  end

  describe '#collapse_id' do
    it 'is derived from the todo id' do
      expect(payload.collapse_id).to eq("todo-#{todo.id}")
    end
  end

  describe '#gitlab_data' do
    it 'carries the structured todo attributes' do
      expect(payload.gitlab_data).to eq(
        version: 1,
        type: 'todo',
        todo_id: todo.id,
        user_id: user.id,
        action: 'assigned',
        target_type: 'Issue',
        project_path: project.full_path,
        iid: issue.iid,
        target_url: Gitlab::UrlBuilder.build(issue),
        note_id: nil,
        created_at: todo.created_at.utc.iso8601(3),
        author_id: author.id,
        author_name: 'Jane Doe',
        author_username: author.username,
        author_avatar_url: author.avatar_url(only_path: false),
        project_id: project.id,
        root_namespace_gid: project.root_namespace.to_global_id.to_s
      )
    end

    context 'when the project is in a subgroup' do
      let_it_be(:root_group) { create(:group) }
      let_it_be(:subgroup) { create(:group, parent: root_group) }
      let_it_be(:nested_project) { create(:project, group: subgroup) }
      let_it_be(:nested_issue) { create(:issue, project: nested_project) }

      let(:todo) { create(:todo, user: user, author: author, project: nested_project, target: nested_issue) }

      it 'names the project and its top-level group, as GraphQL identifies it', :aggregate_failures do
        data = payload.gitlab_data

        expect(data).to include(
          project_id: nested_project.id,
          root_namespace_gid: "gid://gitlab/Group/#{root_group.id}"
        )
        expect(data.keys).not_to include(:group_id)
      end
    end

    context 'when the todo belongs to a group' do
      let_it_be(:group) { create(:group) }

      let(:todo) do
        create(:todo, :member_access_requested, user: user, author: author, project: nil, group: group, target: group)
      end

      it 'names the group, and no project', :aggregate_failures do
        data = payload.gitlab_data

        expect(data).to include(project_path: group.full_path, group_id: group.id)
        expect(data.keys).not_to include(:project_id, :root_namespace_gid)
      end
    end

    context 'when the todo has neither a project nor a group' do
      let_it_be(:key) { create(:key, user: user) }

      let(:todo) do
        create(:todo, action: Todo::SSH_KEY_EXPIRED, user: user, author: user, project: nil, target: key)
      end

      it 'names neither' do
        expect(payload.gitlab_data.keys).not_to include(:project_id, :root_namespace_gid, :group_id)
      end
    end

    it 'names who acted and when, so the app can pick the exact resource the todo was raised for' do
      data = payload.gitlab_data

      expect(Time.zone.parse(data[:created_at])).to be_within(0.001).of(todo.created_at)
      expect(data[:author_avatar_url]).to start_with('http')
    end

    context 'when the todo is attached to a note' do
      let_it_be(:note) { create(:note_on_issue, project: project, noteable: issue) }

      let(:todo) do
        create(:todo, :mentioned, user: user, author: author, project: project, target: issue, note: note)
      end

      it 'exposes the note id' do
        expect(payload.gitlab_data[:note_id]).to eq(note.id)
      end
    end

    context 'when the todo was raised by a failed pipeline job' do
      include ProjectForksHelper

      let_it_be(:target_project) { create(:project, :repository) }
      let_it_be_with_reload(:forked_project) { fork_project(target_project, nil, repository: true) }
      let_it_be(:merge_request) do
        create(:merge_request, source_project: forked_project, target_project: target_project)
      end

      let_it_be(:pipeline) { create(:ci_pipeline, :detached_merge_request_pipeline, merge_request: merge_request) }

      let(:todo) do
        create(:todo, :build_failed, user: user, author: author, project: target_project, target: merge_request)
      end

      before_all do
        forked_project.add_developer(user)
      end

      it 'names the pipeline by the project that ran it, its iid and its id' do
        create(:todo_pipeline_link, todo: todo, pipeline: pipeline)

        data = payload.gitlab_data

        expect(data).to include(
          pipeline_id: pipeline.id,
          pipeline_iid: pipeline.iid,
          pipeline_project_path: forked_project.full_path
        )
        expect(data[:project_path]).to eq(target_project.full_path)
      end

      it 'omits the pipeline keys when no pipeline was recorded with the todo' do
        expect(payload.gitlab_data.keys).not_to include(:pipeline_id, :pipeline_iid, :pipeline_project_path)
      end

      it 'omits the pipeline keys when the project that ran the pipeline is gone' do
        create(:todo_pipeline_link, todo: todo, pipeline: pipeline)
        # A deleted fork leaves its pipelines behind until the loose foreign key cleanup runs.
        ::Ci::Pipeline.id_in(pipeline.id).update_all(project_id: non_existing_record_id)
        todo.reload

        expect(payload.gitlab_data.keys).not_to include(:pipeline_id, :pipeline_iid, :pipeline_project_path)
      end

      it 'omits the pipeline keys when the user cannot read the pipeline' do
        create(:todo_pipeline_link, todo: todo, pipeline: pipeline)
        forked_project.project_feature.update!(builds_access_level: ProjectFeature::DISABLED)

        expect(payload.gitlab_data.keys).not_to include(:pipeline_id, :pipeline_iid, :pipeline_project_path)
      end
    end

    context 'when the todo was raised by a submitted review' do
      let_it_be(:merge_request) { create(:merge_request) }

      let(:todo) do
        create(:todo, :review_submitted, user: user, author: author, project: merge_request.project,
          target: merge_request)
      end

      it 'names the review' do
        link = create(:todo_review_link, todo: todo)

        expect(payload.gitlab_data).to include(review_id: link.review_id)
      end

      it 'omits the review key when no review is tied to the todo' do
        expect(payload.gitlab_data.keys).not_to include(:review_id)
      end
    end

    context 'when a review was requested' do
      let_it_be(:merge_request) { create(:merge_request) }

      let(:todo) do
        create(:todo, :review_requested, user: user, author: author, project: merge_request.project,
          target: merge_request)
      end

      it 'names the head commit when the push was built' do
        expect(payload.gitlab_data).to include(head_sha: merge_request.diff_head_sha)
      end

      it 'names no commit when the merge request has no head commit' do
        allow(merge_request).to receive(:diff_head_sha).and_return(nil)
        allow(todo).to receive(:target).and_return(merge_request)

        expect(payload.gitlab_data.keys).not_to include(:head_sha)
      end
    end

    it 'names no commit for other todos' do
      expect(payload.gitlab_data.keys).not_to include(:head_sha)
    end

    it 'never carries a preview in clear text' do
      expect(Gitlab::MobilePush::Preview).not_to receive(:new)

      expect(payload.gitlab_data.keys).not_to include(:preview)
    end
  end

  describe '#mutable_content?' do
    it 'is false in full mode' do
      expect(payload.mutable_content?).to be(false)
    end
  end

  describe 'the default mode' do
    subject(:payload) { described_class.new(todo) }

    it 'is id_only, so a caller that names no mode sends no todo content', :aggregate_failures do
      expect(payload).to be_id_only
      expect(payload.title).to be_nil
    end
  end

  describe 'id_only mode' do
    subject(:payload) { described_class.new(todo, mode: :id_only) }

    it 'is id_only' do
      expect(payload).to be_id_only
    end

    it 'carries no todo content in the alert fields' do
      expect(payload.title).to be_nil
      expect(payload.subtitle).to be_nil
      expect(payload.thread_id).to be_nil
      expect(payload.body).to eq('You have a new to-do')
    end

    it 'keeps the badge' do
      todo

      expect(payload.badge).to eq(1)
    end

    it 'keeps the collapse id' do
      expect(payload.collapse_id).to eq("todo-#{todo.id}")
    end

    it 'requests mutable content so the app can render on-device' do
      expect(payload.mutable_content?).to be(true)
    end

    it 'restricts the gitlab dict to identifiers' do
      expect(payload.gitlab_data).to eq(
        version: 1,
        type: 'todo',
        todo_id: todo.id,
        user_id: user.id
      )
    end

    context 'when the todo was raised by a failed pipeline job' do
      let(:todo) { create(:todo, :build_failed, user: user, author: author, project: project) }

      it 'still restricts the gitlab dict to identifiers' do
        expect(payload.gitlab_data.keys).to contain_exactly(:version, :type, :todo_id, :user_id)
      end
    end

    context 'when the todo was raised by a submitted review' do
      let_it_be(:merge_request) { create(:merge_request) }

      let(:todo) do
        create(:todo, :review_submitted, user: user, author: author, project: merge_request.project,
          target: merge_request)
      end

      it 'still restricts the gitlab dict to identifiers' do
        create(:todo_review_link, todo: todo)

        expect(payload.gitlab_data.keys).to contain_exactly(:version, :type, :todo_id, :user_id)
      end
    end
  end

  describe 'encrypted mode' do
    subject(:payload) { described_class.new(todo, mode: :encrypted) }

    let(:key) { SecureRandom.random_bytes(32) }
    let(:subscription) do
      build(:mobile_device_push_subscription, user: user, content_key: Base64.strict_encode64(key))
    end

    it 'is encrypted and not id_only' do
      expect(payload).to be_encrypted
      expect(payload).not_to be_id_only
    end

    it 'shows the generic alert and no thread id before the extension runs' do
      expect(payload.title).to be_nil
      expect(payload.subtitle).to be_nil
      expect(payload.body).to eq(described_class::GENERIC_BODY)
      expect(payload.thread_id).to be_nil
    end

    it 'requests mutable content so the extension can open the envelope' do
      expect(payload.mutable_content?).to be(true)
    end

    it 'carries identifiers only in the shared gitlab_data' do
      expect(payload.gitlab_data).to eq(version: 1, type: 'todo', todo_id: todo.id, user_id: user.id)
    end

    describe '#gitlab_data_for' do
      it 'seals the full content for the subscription so only its device opens it' do
        data = payload.gitlab_data_for(subscription)

        expect(data).to include(version: 1, type: 'todo')
        expect(data).not_to have_key(:todo_id)
        envelope = data[:content]
        expect(envelope).to include(alg: 'A256GCM', v: 2)
        expect(envelope[:iat]).to be_within(5).of(Time.current.to_i)

        plaintext = open_envelope(envelope, key: key, device_token: subscription.device_token)
        expect(plaintext['title']).to eq('Fix the frobnicator')
        expect(plaintext['subtitle']).to eq("#{project.full_path} · ##{issue.iid}")
        expect(plaintext['body']).to eq('Jane Doe assigned you.')
        expect(plaintext['thread_id']).to eq("#{project.full_path}##{issue.iid}")
        expect(plaintext['gitlab']).to include(
          'todo_id' => todo.id, 'action' => 'assigned', 'project_path' => project.full_path
        )
      end

      it 'does not open under another device token' do
        envelope = payload.gitlab_data_for(subscription)[:content]

        expect { open_envelope(envelope, key: key, device_token: SecureRandom.hex(32)) }
          .to raise_error(OpenSSL::Cipher::CipherError)
      end

      it 'does not open under another key' do
        envelope = payload.gitlab_data_for(subscription)[:content]

        expect { open_envelope(envelope, key: SecureRandom.random_bytes(32), device_token: subscription.device_token) }
          .to raise_error(OpenSSL::Cipher::CipherError)
      end

      it 'caps long text by bytes to stay under the APNs payload limit' do
        allow(issue).to receive(:title).and_return('x' * 1_000)
        allow(todo).to receive(:target).and_return(issue)

        plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
          key: key, device_token: subscription.device_token)

        expect(plaintext['title'].bytesize).to be <= described_class::ENCRYPTED_TEXT_BYTES
        expect(payload.gitlab_data_for(subscription).to_json.bytesize).to be <= described_class::ENCRYPTED_DATA_BYTES
      end

      it 'caps multi-byte text by bytes without splitting a character' do
        allow(issue).to receive(:title).and_return('🚀' * 255)
        allow(author).to receive(:name).and_return('日本語' * 85)
        allow(todo).to receive(:target).and_return(issue)

        plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
          key: key, device_token: subscription.device_token)

        expect(plaintext['title'].bytesize).to be <= described_class::ENCRYPTED_TEXT_BYTES
        expect(plaintext['title']).to be_valid_encoding
        expect(plaintext['title']).to start_with('🚀')
        expect(plaintext['body'].bytesize).to be <= described_class::ENCRYPTED_TEXT_BYTES
        expect(plaintext['body']).to start_with('日本語')
        expect(payload.gitlab_data_for(subscription).to_json.bytesize).to be <= described_class::ENCRYPTED_DATA_BYTES
      end

      it 'falls back to identifiers when the untruncated fields outgrow the budget' do
        allow(project).to receive(:full_path).and_return("group/#{'p' * 4_000}")
        allow(todo).to receive(:resource_parent).and_return(project)

        expect(payload.gitlab_data_for(subscription)).to eq(
          version: 1, type: 'todo', todo_id: todo.id, user_id: user.id
        )
      end

      it 'falls back to identifiers when the stored key does not decode' do
        subscription.content_key = 'not-base64!'

        expect(payload.gitlab_data_for(subscription)).to eq(
          version: 1, type: 'todo', todo_id: todo.id, user_id: user.id
        )
      end

      context 'with a real preview' do
        let_it_be_with_reload(:project) { create(:project, :repository) }
        let_it_be(:pipeline) { create(:ci_pipeline, :failed, project: project) }
        let_it_be(:stage) { create(:ci_stage, pipeline: pipeline, name: 'test', position: 0, status: :failed) }

        let(:todo) { create(:todo, :build_failed, user: user, author: author, project: project) }

        before_all do
          project.add_developer(user)
          create(:ci_build, :failed, pipeline: pipeline, ci_stage: stage, stage_idx: 0, name: 'rspec')
        end

        before do
          create(:todo_pipeline_link, todo: todo, pipeline: pipeline)
        end

        it 'seals the preview of the linked pipeline' do
          plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
            key: key, device_token: subscription.device_token)

          expect(plaintext['gitlab']['preview']).to include('failed_jobs_count' => 1)
        end

        it 'seals no preview when the recipient cannot read the pipeline' do
          project.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
          project.team.truncate

          plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
            key: key, device_token: subscription.device_token)

          expect(plaintext['gitlab']).not_to have_key('preview')
        end
      end

      context 'with a preview' do
        let(:preview) { { stages: [{ name: 'test', status: 'failed' }], failed_jobs_count: 1 } }

        before do
          allow_next_instance_of(Gitlab::MobilePush::Preview) do |instance|
            allow(instance).to receive(:to_h).and_return(preview)
          end
        end

        it 'seals the preview with the content' do
          plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
            key: key, device_token: subscription.device_token)

          expect(plaintext['gitlab']['preview']).to eq(
            'stages' => [{ 'name' => 'test', 'status' => 'failed' }], 'failed_jobs_count' => 1
          )
        end

        it 'builds the preview once for all devices' do
          expect(Gitlab::MobilePush::Preview).to receive(:new).once.and_call_original

          2.times { payload.gitlab_data_for(subscription) }
        end

        context 'when the preview would outgrow the budget' do
          let(:preview) do
            { failed_jobs_count: 1, log_job: 'rspec', log_tail: 'x' * described_class::ENCRYPTED_DATA_BYTES }
          end

          it 'leaves the log tail out first' do
            data = payload.gitlab_data_for(subscription)
            plaintext = open_envelope(data[:content], key: key, device_token: subscription.device_token)

            expect(plaintext['gitlab']['preview']).to eq('failed_jobs_count' => 1, 'log_job' => 'rspec')
            expect(data.to_json.bytesize).to be <= described_class::ENCRYPTED_DATA_BYTES
          end

          context 'when it outgrows the budget without the log tail too' do
            let(:preview) do
              { files: [{ path: 'x' * described_class::ENCRYPTED_DATA_BYTES }], log_tail: 'x' }
            end

            it 'sends the content without it' do
              data = payload.gitlab_data_for(subscription)
              plaintext = open_envelope(data[:content], key: key, device_token: subscription.device_token)

              expect(plaintext['title']).to eq('Fix the frobnicator')
              expect(plaintext['gitlab']).not_to have_key('preview')
              expect(data.to_json.bytesize).to be <= described_class::ENCRYPTED_DATA_BYTES
            end
          end
        end

        context 'when the feature flag is enabled for another user only' do
          before do
            stub_feature_flags(mobile_push_preview: create(:user))
          end

          it 'builds no preview' do
            expect(Gitlab::MobilePush::Preview).not_to receive(:new)

            plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
              key: key, device_token: subscription.device_token)

            expect(plaintext['gitlab']).not_to have_key('preview')
          end
        end

        context 'when the feature flag is enabled for the recipient only' do
          before do
            stub_feature_flags(mobile_push_preview: user)
          end

          it 'seals the preview' do
            plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
              key: key, device_token: subscription.device_token)

            expect(plaintext['gitlab']).to have_key('preview')
          end
        end

        context 'when the feature flag is disabled' do
          before do
            stub_feature_flags(mobile_push_preview: false)
          end

          it 'builds no preview' do
            expect(Gitlab::MobilePush::Preview).not_to receive(:new)

            plaintext = open_envelope(payload.gitlab_data_for(subscription)[:content],
              key: key, device_token: subscription.device_token)

            expect(plaintext['gitlab']).not_to have_key('preview')
          end
        end
      end
    end
  end

  describe 'full mode #gitlab_data_for' do
    it 'is the shared gitlab_data' do
      subscription = build(:mobile_device_push_subscription, user: user)

      expect(payload.gitlab_data_for(subscription)).to eq(payload.gitlab_data)
    end
  end
end
