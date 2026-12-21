# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'ci/variables/_content.html.haml', feature_category: :pipeline_composition do
  def limit_text(limit)
    format(
      s_('CiVariables|Variables store information that you can use in job scripts. ' \
        'Each %{entity} can define a maximum of %{limit} variables.'),
      entity: :project, limit: limit
    )
  end

  it 'shows the variable limit' do
    render partial: 'ci/variables/content', locals: { entity: :project, variable_limit: 5 }

    expect(rendered).to have_text(limit_text(5))
  end

  it 'omits the limit when there is none' do
    render partial: 'ci/variables/content', locals: { entity: :project, variable_limit: 0 }

    expect(rendered).to have_text(s_('CiVariables|Variables store information that you can use in job scripts.'))
    expect(rendered).to have_no_text(limit_text(0))
  end
end
