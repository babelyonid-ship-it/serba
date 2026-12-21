# frozen_string_literal: true

module Issuable # rubocop:disable Gitlab/BoundedContexts -- existing module we need for looking up callback classes
  module Callbacks
    class Labels < Base
      include ::Gitlab::Utils::StrongMemoize

      ALLOWED_PARAMS = %i[labels add_labels remove_labels label_ids add_label_ids remove_label_ids].freeze

      def after_initialize
        params[:label_ids] = params[:add_label_ids] = [] if excluded_in_new_type?
        return unless ALLOWED_PARAMS.any? { |param| params.key?(param) }
        return unless has_permission?(:"set_#{issuable.to_ability_name}_metadata")

        validate_labels_limit_before_creating!
        normalize_and_filter_label_params!

        existing_label_ids = issuable.label_ids.sort
        new_label_ids = compute_new_label_ids.sort

        validate_labels_limit!(new_label_ids)

        issuable.label_ids = new_label_ids
        issuable.touch if issuable.persisted? && existing_label_ids != new_label_ids
      end

      private

      def validate_labels_limit!(new_label_ids)
        return unless issuable.labels_limit_exceeded?(new_label_ids)

        raise_error issuable.labels_limit_exceeded_message
      end

      # @note Unknown titles are created before the final ids are checked, so a request whose new
      #   titles alone are past the limit is rejected before any label is written. Missing titles
      #   never outnumber the titles sent, so the lookup only runs for a request that can be rejected.
      def validate_labels_limit_before_creating!
        return unless new_titles_exceed_limit?(sent_titles)
        return unless new_titles_exceed_limit?(titles_to_create)

        raise_error issuable.labels_limit_exceeded_message
      end

      # @note Only a replace may shrink an item that is already over the limit, so added titles are
      #   compared with the limit alone. An over-limit item that removes labels while adding more new
      #   titles than the limit is rejected here, although the final check would let it shrink.
      def new_titles_exceed_limit?(titles)
        current_count = replacing_labels? ? issuable.label_ids.size : 0

        issuable.labels_count_exceeds_limit?(titles.size, current_count: current_count)
      end

      def sent_titles
        title_params.flat_map { |key| available_labels_service.titles_in(key) }.uniq
      end

      # @note Only users who can create labels get new ones, as Labels::FindOrCreateService decides it.
      def titles_to_create
        return [] unless Ability.allowed?(current_user, :create_label, issuable.resource_parent)

        title_params.flat_map { |key| available_labels_service.missing_titles(key) }.uniq
      end

      # @note Mirrors normalize_and_filter_param: titles are ignored when the id param is present.
      def title_params
        keys = []
        keys << :labels unless params[:label_ids]
        keys << :add_labels unless params[:add_label_ids]
        keys
      end

      def replacing_labels?
        params.values_at(:label_ids, :labels).compact.any?
      end

      def normalize_and_filter_label_params!
        normalize_and_filter_param(:add_label_ids, :add_labels)
        normalize_and_filter_param(:remove_label_ids, :remove_labels, create_when_missing: false)
        normalize_and_filter_param(:label_ids, :labels)
      end

      def compute_new_label_ids
        existing_label_ids = issuable.label_ids || []
        new_label_ids = params[:label_ids] || existing_label_ids

        new_label_ids |= params[:add_label_ids] if params[:add_label_ids]
        new_label_ids -= params[:remove_label_ids] if params[:remove_label_ids]

        new_label_ids = new_label_ids.uniq
        candidate_label_ids = new_label_ids - existing_label_ids
        assignable_label_ids = available_labels_service.filter_assignable_label_ids(candidate_label_ids)
        new_label_ids &= existing_label_ids | assignable_label_ids

        restore_removed_locked_labels(new_label_ids)
      end

      # Restore any locked labels that the user is attempting to remove
      def restore_removed_locked_labels(new_label_ids)
        return new_label_ids unless issuable.supports_lock_on_merge?
        return new_label_ids unless issuable.label_ids.present?

        removed_label_ids = issuable.label_ids - new_label_ids
        removed_locked_label_ids = available_labels_service.filter_locked_label_ids(removed_label_ids)

        new_label_ids + removed_locked_label_ids
      end

      def normalize_and_filter_param(id_param_name, title_param_name, create_when_missing: true)
        if params[id_param_name]
          params[id_param_name] = available_labels_service.filter_labels_ids_in_param(id_param_name)
        elsif params[title_param_name]
          params[id_param_name] =
            if create_when_missing
              available_labels_service.find_or_create_by_titles(title_param_name).map(&:id)
            else
              available_labels_service.find_all_by_titles(title_param_name).map(&:id)
            end
        end
      end

      def available_labels_service
        ::Labels::AvailableLabelsService.new(current_user, issuable.resource_parent, params)
      end
      strong_memoize_attr :available_labels_service
    end
  end
end

Issuable::Callbacks::Labels.prepend_mod
