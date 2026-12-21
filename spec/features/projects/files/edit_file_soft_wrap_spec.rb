# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Projects > Files > User uses soft wrap while editing file', :js, feature_category: :source_code_management do
  include Features::SourceEditorSpecHelpers

  before do
    project = create(:project, :repository)
    user = project.first_owner
    sign_in user
    visit project_new_blob_path(project, 'master', file_name: 'test_file-name')

    editor_set_value(
      'Touch water with paw then recoil in horror chase dog then
      run away chase the pig around the house eat owner\'s food, and knock
      dish off table head butt cant eat out of my own dish. Cat is love, cat
      is life rub face on everything poop on grasses so meow. Playing with
      balls of wool flee in terror at cucumber discovered on floor run in
      circles tuxedo cats always looking dapper, but attack dog, run away
      and pretend to be victim so all of a sudden cat goes crazy, yet chase
      laser. Make muffins sit in window and stare ooo, a bird! yum lick yarn
      hanging out of own butt jump off balcony, onto stranger\'s head yet
      chase laser. Purr for no reason stare at ceiling hola te quiero.'.squish
    )
  end

  let(:toggle_button) { find('.soft-wrap-toggle') }

  it 'user clicks the "Soft wrap" button and then "No wrap" button' do
    wrapped_content_width = get_content_width

    toggle_button.click

    expect(toggle_button).to have_text 'Soft wrap'
    wait_for('unwrapped content width') { get_content_width > wrapped_content_width }
    unwrapped_content_width = get_content_width
    expect(unwrapped_content_width).to be > wrapped_content_width

    toggle_button.click

    expect(toggle_button).to have_text 'No wrap'
    wait_for('wrapped content width') { get_content_width < unwrapped_content_width }
    expect(get_content_width).to be < unwrapped_content_width
  end

  def get_content_width
    find('.view-lines', visible: false)[:style][/width: (\d+)/, 1].to_i
  end
end
