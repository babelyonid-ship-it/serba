# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Authn::IdentityClaimRules, feature_category: :system_access do
  describe '#accept?' do
    using RSpec::Parameterized::TableSyntax

    subject(:rules) { described_class.new(provider: provider, extern_uid: extern_uid) }

    context 'with values the Topology Service accepts' do
      where(:provider, :extern_uid) do
        'github'         | '12345'
        'openid_connect' | 'a b:c/ü'
        'saml.idp-1'     | 'x'
        ('p' * 255)      | '12345'
        'github'         | ('x' * 2048)
        'saml_group'     | '12345'
      end

      with_them do
        it { is_expected.to be_accept }
      end
    end

    context 'with a provider the Topology Service refuses' do
      where(:provider) do
        ['group_saml', 'Group_SAML', 'my provider', 'my:provider', '', nil, ('p' * 256), "github\n"]
      end

      with_them do
        let(:extern_uid) { '12345' }

        it { is_expected.not_to be_accept }
      end
    end

    context 'with an extern_uid the Topology Service refuses' do
      where(:extern_uid) do
        ['', nil, ('x' * 2049), ('ü' * 1025), "123\n45", "123\x7F45", "\t12345"]
      end

      with_them do
        let(:provider) { 'github' }

        it { is_expected.not_to be_accept }
      end
    end
  end
end
