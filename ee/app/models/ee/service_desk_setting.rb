# frozen_string_literal: true

module EE
  module ServiceDeskSetting
    extend ActiveSupport::Concern
    extend ::Gitlab::Utils::Override

    prepended do
      belongs_to :file_template_project, class_name: "Project"
    end

    override :source_template_project
    def source_template_project
      file_template_project
    end
  end
end
