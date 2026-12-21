# frozen_string_literal: true

module Gitlab
  module BackgroundOperation
    # {ReencryptEncryptedColumns} for the tables keyed on `user_id`, such as `atlassian_identities`
    class ReencryptEncryptedColumnsByUserId < ReencryptEncryptedColumns
      cursor :user_id
    end
  end
end
