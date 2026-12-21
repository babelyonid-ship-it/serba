# frozen_string_literal: true

module RuboCop
  module Cop
    module Database
      # Disallows FactoryBot in database seeds and development fixtures.
      #
      # Factories are written for tests and change with them, so seeds that
      # use them can break without warning.
      #
      # @example
      #
      #   # bad
      #   FactoryBot.create(:label, title: 'seed', project: project)
      #
      #   # good
      #   ProjectLabel.create!(title: 'seed', project: project)
      class AvoidFactoryBotInSeeds < RuboCop::Cop::Base
        MSG = 'Avoid FactoryBot in database seeds. Factories change with tests and can break seeds. ' \
          'Create records with models or services instead. ' \
          'See https://docs.gitlab.com/development/development_seed_files/#avoid-factorybot-in-seed-files'

        # @!method factory_bot_const?(node)
        def_node_matcher :factory_bot_const?, <<~PATTERN
          (const {nil? cbase} :FactoryBot)
        PATTERN

        def on_const(node)
          return unless factory_bot_const?(node)

          add_offense(node)
        end
      end
    end
  end
end
