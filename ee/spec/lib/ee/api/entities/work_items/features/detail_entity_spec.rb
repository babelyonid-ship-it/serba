# frozen_string_literal: true

require 'spec_helper'

RSpec.describe API::Entities::WorkItems::Features::DetailEntity, feature_category: :duo_agent_platform do
  describe 'agent_presence' do
    let(:work_item) { build_stubbed(:work_item) }

    let(:presence) { instance_double(Ai::DuoWorkflows::AgentPresencePresenter) }
    let(:entity_options) { { requested_features: [:agent_presence] } }

    subject(:representation) { described_class.new(work_item, entity_options).as_json }

    context 'when the sessions were not preloaded' do
      it 'exposes null' do
        expect(representation).to include(agent_presence: nil)
      end
    end

    context 'when the preloaded sessions have none for the work item' do
      let(:entity_options) { super().merge(agent_presence_sessions: {}) }

      it 'exposes null' do
        expect(representation).to include(agent_presence: nil)
      end
    end

    context 'when the work item has a preloaded session' do
      let(:entity_options) { super().merge(agent_presence_sessions: { work_item.id => presence }) }

      before do
        allow(API::Entities::WorkItems::Features::AgentPresence)
          .to receive(:represent).with(presence, anything).and_return({ session_id: 'gid://stub' })
      end

      it 'exposes the presence' do
        expect(representation).to include(agent_presence: { session_id: 'gid://stub' })
      end
    end
  end
end
