# frozen_string_literal: true

module Gitlab
  module MobilePush
    # Builds the APNs notification content for a todo. The copy mirrors the
    # GitLab mobile app's to-do list (`Todo.actionText` / `showAuthor` in the
    # app) so pushes read exactly like the rows they open.
    #
    # The `gitlab` dict also names who acted (`author_*`) and when the todo was
    # raised (`created_at`), what a to-do list row knows and a tap on the push
    # otherwise does not. A `review_submitted` todo's dict also names the
    # review (`review_id`), so the app opens exactly that review instead of
    # picking it out of the merge request's discussions by author and time.
    # An `unmergeable` todo whose automatic merge was canceled says why: its
    # linked system note's action picks the same sentence as the To-Do List
    # (`TODO_UNMERGEABLE_REASONS` in `todos/constants.js`).
    #
    # A `build_failed` todo's dict also names the pipeline its failed job
    # belongs to (`pipeline_*`), recorded with the todo, so the app opens
    # exactly that pipeline instead of guessing it from the todo's time among
    # the merge request's pipelines. Its id is what the pipeline's page is
    # addressed by, so the app can ask about that page (whether a Duo fix
    # already ran for it) while it reads the pipeline, not after.
    #
    # The dict also says what `project_path` is the path of: a project
    # (`project_id`, with its root namespace as the global id GraphQL returns
    # for it, `root_namespace_gid`) or a group (`group_id`). The app needs
    # these to ask what applies to the project (Duo, a flow) while it reads
    # the target, not after; without them it first has to look them up.
    #
    # In :id_only mode (the subscription's payload_mode, or a subscription
    # without a content key) no user content leaves the instance: the alert
    # is a fixed generic sentence and the `gitlab` dict carries identifiers
    # only. `mutable-content` is set, but the app's notification service
    # extension has no network: it shows the alert as it arrived, and a tap
    # opens the to-do list.
    #
    # In :encrypted mode (a subscription with a content key) the alert is the
    # same generic sentence and `mutable-content` is set, but the `gitlab`
    # dict carries the full-mode content sealed for that one device
    # (`gitlab_data_for`, EncryptedContent): Apple relays it, the extension
    # opens it, and neither title nor body is ever in the clear off the
    # instance. Only this sealed content also carries the `preview` (Preview):
    # what the app draws when the notification is expanded.
    #
    # A `review_requested` todo's dict names the merge request's head commit
    # when the push was built (`head_sha`), the commit the preview's sizes
    # describe, so an approval sent from the notification is refused when the
    # branch has moved since.
    #
    # Only specs build :full mode, which carries the to-do's content in clear
    # text. Nothing in the product sends it.
    class Payload
      include Gitlab::Utils::StrongMemoize

      GENERIC_BODY = 'You have a new to-do'
      # Byte caps that keep an encrypted push under APNs' 4 KB limit: per alert
      # text, and for the sealed `gitlab` dict's JSON (the rest is the fixed `aps`
      # block). Bytes, not characters: CJK and emoji take three to four each.
      ENCRYPTED_TEXT_BYTES = 300
      ENCRYPTED_DATA_BYTES = 3_500
      ACTION_PHRASES = {
        'assigned' => 'assigned you.',
        'review_requested' => 'requested a review.',
        'mentioned' => 'mentioned you.',
        'directly_addressed' => 'mentioned you.',
        'build_failed' => 'The pipeline failed.',
        'marked' => 'added a to-do item.',
        'approval_required' => 'created a merge request you can approve.',
        'added_approver' => 'created a merge request you can approve.',
        'unmergeable' => 'Can no longer be merged because of conflicts.',
        'merge_train_removed' => 'Removed from Merge Train.',
        'review_submitted' => 'reviewed your merge request.',
        'review_approved' => 'approved your merge request.',
        'review_changes_requested' => 'requested changes to your merge request.',
        'member_access_requested' => 'has requested access.',
        'okr_checkin_requested' => 'requested an OKR update.',
        'duo_workflow_input_required' => 'Approval needed to proceed with next step.',
        'ssh_key_expired' => 'Your SSH key has expired.',
        'ssh_key_expiring_soon' => 'Your SSH key is expiring soon.'
      }.freeze

      # Why the automatic merge was canceled, by the action of the system note
      # linked to an `unmergeable` todo. The same sentences as the To-Do List.
      UNMERGEABLE_REASON_PHRASES = {
        'auto_merge_aborted_target_branch_updated' =>
          'The automatic merge was canceled because the target branch was updated.',
        'auto_merge_aborted_target_branch_merged' =>
          'The automatic merge was canceled because the target branch was merged.',
        'auto_merge_aborted_source_branch_updated' =>
          'The automatic merge was canceled because the source branch was updated.'
      }.freeze

      # Actions whose phrase is a standalone sentence. The app hides the
      # author for these (`showAuthor == false`), so the body does too.
      AUTHORLESS_ACTIONS = %w[
        build_failed
        unmergeable
        merge_train_removed
        duo_workflow_input_required
        ssh_key_expired
        ssh_key_expiring_soon
      ].freeze

      def initialize(todo, mode: :id_only)
        @todo = todo
        @mode = mode.to_sym
      end

      def id_only?
        mode == :id_only
      end

      def encrypted?
        mode == :encrypted
      end

      # @return [String, nil] what the alert shows before the extension runs
      def title
        return if id_only? || encrypted?

        full_title
      end

      def subtitle
        return if id_only? || encrypted?

        full_subtitle
      end

      def body
        return GENERIC_BODY if id_only? || encrypted?

        full_body
      end

      def badge
        todo.user.todos_pending_count
      end

      def thread_id
        return if id_only? || encrypted?

        full_thread_id
      end

      def collapse_id
        "todo-#{todo.id}"
      end

      def mutable_content?
        id_only? || encrypted?
      end

      # @return [Hash] the `gitlab` object for `subscription`: in encrypted mode
      #   the full content sealed under that device's key, otherwise `gitlab_data`
      def gitlab_data_for(subscription)
        return gitlab_data unless encrypted?

        key = subscription.content_key_bytes
        # A subscription whose key no longer decodes is sent as id_only.
        return id_only_gitlab_data unless key

        # What goes when the content outgrows the budget: the log tail first,
        # then the rest of the preview. The untruncated fields (paths, URLs)
        # can still outgrow it alone; the push then goes out as id_only.
        [preview, preview.except(:log_tail), {}].uniq.each do |shown|
          sealed = {
            version: 1,
            type: 'todo',
            content: EncryptedContent.seal(
              Gitlab::Json.dump(plaintext_for_extension(preview: shown)),
              key: key,
              device_token: subscription.device_token
            )
          }

          return sealed if Gitlab::Json.dump(sealed).bytesize <= ENCRYPTED_DATA_BYTES
        end

        id_only_gitlab_data
      end

      def gitlab_data
        return id_only_gitlab_data if id_only? || encrypted?

        full_gitlab_data
      end

      private

      def id_only_gitlab_data
        { version: 1, type: 'todo', todo_id: todo.id, user_id: todo.user_id }
      end

      def full_gitlab_data
        {
          version: 1,
          type: 'todo',
          todo_id: todo.id,
          user_id: todo.user_id,
          action: action,
          target_type: todo.target_type,
          project_path: full_path,
          iid: todo.target.try(:iid),
          target_url: todo.target_url,
          note_id: todo.note_id,
          created_at: todo.created_at.utc.iso8601(3),
          author_id: todo.author_id,
          author_name: todo.author_name,
          author_username: todo.author.username,
          author_avatar_url: todo.author.avatar_url(only_path: false),
          **parent_data,
          **pipeline_data,
          **review_data,
          **review_request_data
        }
      end

      attr_reader :todo, :mode

      # @note The keys are the ones the app's `NotificationService.swift` reads.
      def plaintext_for_extension(preview: {})
        {
          title: full_title.truncate_bytes(ENCRYPTED_TEXT_BYTES),
          subtitle: full_subtitle.truncate_bytes(ENCRYPTED_TEXT_BYTES),
          body: full_body.truncate_bytes(ENCRYPTED_TEXT_BYTES),
          thread_id: full_thread_id,
          gitlab: full_gitlab_data.merge(preview.present? ? { preview: preview } : {})
        }.compact
      end

      def preview
        return {} unless Feature.enabled?(:mobile_push_preview, todo.user)

        Preview.new(todo, pipeline: readable_pipeline).to_h
      end
      strong_memoize_attr :preview

      def full_title
        target_title.presence || reference
      end

      def full_subtitle
        [full_path, reference].compact_blank.join(' · ')
      end

      def full_body
        return action_phrase if AUTHORLESS_ACTIONS.include?(action)

        [todo.author_name, action_phrase].compact_blank.join(' ')
      end

      def full_thread_id
        "#{full_path}#{reference.presence || "/#{todo.target_type}/#{todo.target_id}"}"
      end

      def action
        todo.action_name.to_s
      end

      def action_phrase
        unmergeable_reason_phrase ||
          ACTION_PHRASES.fetch(action) { "#{action.tr('_', ' ')}." }
      end

      # @return [String, nil] why the automatic merge was canceled, for an
      #   `unmergeable` todo linked to the abort note; nil for conflicts
      def unmergeable_reason_phrase
        return unless action == 'unmergeable'

        UNMERGEABLE_REASON_PHRASES[todo.note&.system_note_metadata&.action]
      end

      def target_title
        todo.target.try(:title) || todo.target.try(:name)
      end

      def reference
        return '' unless todo.target.respond_to?(:to_reference)

        todo.target_reference.to_s
      end

      def full_path
        todo.resource_parent&.full_path
      end

      def parent_data
        project = todo.project
        return { group_id: todo.group_id }.compact unless project

        { project_id: project.id, root_namespace_gid: project.root_namespace.to_global_id.to_s }
      end

      # @note Keyed by the pipeline's own project, not the merge request's: a
      #   fork's merge request runs its pipelines in the fork. A deleted fork
      #   leaves its pipelines without a project until loose foreign keys run.
      def pipeline_data
        pipeline = readable_pipeline
        return {} unless pipeline

        { pipeline_id: pipeline.id, pipeline_iid: pipeline.iid, pipeline_project_path: pipeline.project.full_path }
      end

      def readable_pipeline
        pipeline = ::Gitlab::Ci::Pipeline::BulkByIdLookup.new(todo.pipeline_id).execute.first
        return unless pipeline&.project
        # Same check as GraphQL Todo.pipeline: the recipient can read the merge
        # request, but not necessarily the pipeline, which can be in a fork.
        return unless Ability.allowed?(todo.user, :read_pipeline, pipeline)

        pipeline
      end
      strong_memoize_attr :readable_pipeline

      def review_request_data
        return {} unless action == 'review_requested'

        head_sha = todo.target.try(:diff_head_sha)
        return {} unless head_sha

        { head_sha: head_sha }
      end

      def review_data
        review_id = todo.review_id
        return {} unless review_id

        { review_id: review_id }
      end
    end
  end
end
