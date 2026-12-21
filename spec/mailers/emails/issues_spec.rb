# frozen_string_literal: true

require 'spec_helper'
require 'email_spec'

RSpec.describe Emails::Issues, feature_category: :team_planning do
  include EmailSpec::Matchers

  let_it_be(:user) { create(:user) }

  it 'adds email methods to Notify' do
    described_class.instance_methods.each do |email_method|
      expect(Notify).to respond_to(email_method)
    end
  end

  describe '#issues_csv_email' do
    let_it_be(:empty_project) { create(:project, path: 'myproject') }
    let(:export_status) { { truncated: false, rows_expected: 3, rows_written: 3 } }
    let(:attachment) { subject.attachments.first }

    subject { Notify.issues_csv_email(user, empty_project, "dummy content", export_status) }

    it_behaves_like 'export csv email', 'issues'
  end
end
