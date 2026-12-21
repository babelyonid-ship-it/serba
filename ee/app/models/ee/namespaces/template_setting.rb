# frozen_string_literal: true

module EE
  module Namespaces
    module TemplateSetting
      extend ActiveSupport::Concern

      prepended do
        scope :with_duo_template_project_ids, ->(project_ids) { where(duo_template_project_id: project_ids) }
        scope :with_duo_template_project_and_namespace, -> {
          where.not(duo_template_project_id: nil).includes(duo_template_project: :namespace)
        }
        scope :with_namespace_and_duo_template_project_pairs, ->(pairs) {
          where([:namespace_id, :duo_template_project_id] => pairs)
        }
      end

      def checked_duo_template_project
        project = duo_template_project

        project if project&.namespace&.traversal_ids&.include?(namespace_id)
      end
    end
  end
end
