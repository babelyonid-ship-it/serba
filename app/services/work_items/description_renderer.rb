# frozen_string_literal: true

module WorkItems
  # Renders work item descriptions in one pass and stores the result on
  # +redacted_description_html+. Shared by the Work Items REST API and GraphQL
  # +descriptionHtml+, so both stay byte-for-byte the same as
  # +MarkupHelper.markdown_field+ for a single work item.
  class DescriptionRenderer
    def initialize(user:)
      @user = user
    end

    def render(work_items)
      pending = Array(work_items).reject(&:redacted_description_html)
      return if pending.empty?

      # MarkupHelper.markdown_field, used for a single work item, links uploads by path without the host.
      # ObjectRenderer adds the host unless only_path is set, so without it list and detail HTML would differ.
      Banzai::ObjectRenderer
        .new(user: @user, redaction_context: { only_path: true })
        .render(pending, :description)

      # MarkupHelper#prepare_for_rendering preserves newlines on the per-item path; match its output byte for byte.
      pending.each do |work_item|
        work_item.redacted_description_html = Hamlit::RailsHelpers.preserve(work_item.redacted_description_html)
      end
    end
  end
end
