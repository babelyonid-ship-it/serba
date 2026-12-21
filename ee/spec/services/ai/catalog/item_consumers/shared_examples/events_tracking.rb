# frozen_string_literal: true

RSpec.shared_examples_for 'ItemConsumers::EventsTracking' do
  let(:event_name) { 'create_ai_catalog_item_consumer' }
  let(:project) { build(:project) }
  let(:group) { build(:group) }
  let(:item_consumer) { build_stubbed(:ai_catalog_item_consumer, project:, group:) }

  let(:builder_properties) do
    {
      item_type: 'custom_agent',
      custom_item_id: item_consumer.item.id
    }
  end

  before do
    allow(Ai::Catalog::Tracking::EventPropertiesBuilder).to receive(:new)
      .with(item: item_consumer.item, version: item_consumer.pinned_version)
      .and_return(instance_double(Ai::Catalog::Tracking::EventPropertiesBuilder, to_h: builder_properties))
  end

  context 'when no flow_triggers are provided' do
    it 'tracks an event without a triggers property' do
      expect(subject).to receive(:track_internal_event).with(
        event_name,
        user: subject.send(:current_user),
        project: project,
        namespace: group,
        additional_properties: builder_properties.merge(
          label: item_consumer.enabled.to_s,
          property: item_consumer.locked.to_s,
          consumer_kind: 'direct'
        )
      )

      subject.track_item_consumer_event(item_consumer, event_name, [])
    end
  end

  context 'when flow_triggers with event_types are provided' do
    let(:flow_triggers) do
      [
        instance_double(Ai::FlowTrigger, id: 2, event_types: [
          Ai::FlowTrigger::EVENT_TYPES[:merge_request], Ai::FlowTrigger::EVENT_TYPES[:assign]
        ]),
        instance_double(Ai::FlowTrigger, id: 1, event_types: [
          Ai::FlowTrigger::EVENT_TYPES[:mention], Ai::FlowTrigger::EVENT_TYPES[:merge_request]
        ])
      ]
    end

    it 'tracks an event with a triggers property joining the event types of every trigger once' do
      expect(subject).to receive(:track_internal_event).with(
        event_name,
        user: subject.send(:current_user),
        project: project,
        namespace: group,
        additional_properties: builder_properties.merge(
          label: item_consumer.enabled.to_s,
          property: item_consumer.locked.to_s,
          consumer_kind: 'direct',
          triggers: 'mention,merge_request,assign'
        )
      )

      subject.track_item_consumer_event(item_consumer, event_name, flow_triggers)
    end
  end
end
