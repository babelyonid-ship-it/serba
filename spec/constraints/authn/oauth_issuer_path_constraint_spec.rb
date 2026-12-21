# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthIssuerPathConstraint, feature_category: :system_access do
  using RSpec::Parameterized::TableSyntax

  describe '#matches?' do
    subject { described_class.new.matches?(request) }

    let(:request) { instance_double(ActionDispatch::Request, path_parameters: { issuer_path: issuer_path }) }

    where(:relative_url_root, :issuer_path, :result) do
      ''              | 'gitlab'        | false
      '/gitlab'       | 'gitlab'        | true
      '/gitlab/'      | 'gitlab'        | true
      '/gitlab'       | 'other'         | false
      '/gitlab'       | 'gitlab/api'    | false
      '/group/gitlab' | 'group/gitlab'  | true
      '/group/gitlab' | 'gitlab'        | false
    end

    with_them do
      before do
        stub_config_setting(relative_url_root: relative_url_root)
      end

      it { is_expected.to be(result) }
    end
  end
end
