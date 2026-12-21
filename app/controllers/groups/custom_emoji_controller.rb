# frozen_string_literal: true

module Groups
  class CustomEmojiController < Groups::ApplicationController
    before_action :authenticate_user!, only: :new
    before_action :authorize_create_custom_emoji!, only: :new

    feature_category :code_review_workflow
    urgency :low

    def new
      render :index
    end
  end
end
