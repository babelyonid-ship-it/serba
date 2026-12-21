# frozen_string_literal: true

module API
  module Entities
    class UserProfile < User
      include Users::BioHtml
      include Users::LocalTimeIso8601
    end
  end
end
