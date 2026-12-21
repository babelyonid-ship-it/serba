# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    # {ReencryptEncryptedColumns} for the tables keyed on `project_id`, such as `project_settings`
    class ReencryptEncryptedColumnsByProjectId < ReencryptEncryptedColumns
      cursor :project_id
    end
  end
end
