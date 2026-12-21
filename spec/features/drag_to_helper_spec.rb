# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DragTo, :js, feature_category: :tooling do
  include described_class

  let(:recorded_events) { page.evaluate_script('window.dragEvents') }

  def render_list_after_delay
    visit new_user_session_path

    execute_script(<<~JS)
      window.dragEvents = [];
      setTimeout(() => {
        const list = document.createElement('ul');
        list.id = 'drag-list';
        for (let i = 0; i < 3; i += 1) {
          const item = document.createElement('li');
          item.textContent = `Item ${i}`;
          item.style.height = '40px';
          list.appendChild(item);
        }
        ['pointerdown', 'mouseup'].forEach((type) => {
          list.addEventListener(type, (event) => window.dragEvents.push(event.type));
        });
        document.body.appendChild(list);
      }, 500);
    JS
  end

  def drag_list_items(**options)
    drag_to(selector: '#drag-list', from_index: 0, to_index: 1, duration: 100, **options)
  end

  it 'loads the simulateDrag test utility on the page' do
    visit new_user_session_path

    expect(page.evaluate_script('typeof window.simulateDrag')).to eq('function')
  end

  it 'waits for a delayed list to render before dragging' do
    render_list_after_delay

    drag_list_items

    expect(recorded_events).to include('pointerdown', 'mouseup')
  end

  context 'when perform_drop is false' do
    it 'drags without dropping', :aggregate_failures do
      render_list_after_delay

      drag_list_items(perform_drop: false)

      expect(recorded_events).to include('pointerdown')
      expect(recorded_events).not_to include('mouseup')
    end
  end
end
