# frozen_string_literal: true

module Gitlab
  module Ci
    module Status
      module Bridge
        class Play < Status::Build::Play
          def has_action?
            Ability.allowed?(user, :play_job, subject)
          end

          def self.matches?(bridge, _user)
            bridge.playable?
          end
        end
      end
    end
  end
end
