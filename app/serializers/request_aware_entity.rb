# frozen_string_literal: true

module RequestAwareEntity
  extend ActiveSupport::Concern

  included do
    include Gitlab::Routing
    include GitlabRoutingHelper
  end

  def request
    options.fetch(:request, nil)
  end
end
