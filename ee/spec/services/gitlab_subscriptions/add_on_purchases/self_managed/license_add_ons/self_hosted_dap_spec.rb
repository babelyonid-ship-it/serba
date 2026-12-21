# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSubscriptions::AddOnPurchases::SelfManaged::LicenseAddOns::SelfHostedDap,
  :aggregate_failures, feature_category: :"add-on_provisioning" do
  using RSpec::Parameterized::TableSyntax

  subject(:add_on_license) { described_class.new(restrictions) }

  let_it_be(:add_on) { GitlabSubscriptions::SystemDefined::AddOn.find_by!(name: 'self_hosted_dap') }
  let(:restrictions) do
    start_date = Date.current

    {
      add_on_products: {
        "self_hosted_dap" => [
          {
            "quantity" => 1,
            "started_on" => start_date.to_s,
            "expires_on" => (start_date + 1.year).to_s,
            "purchase_xid" => "C-0000001",
            "trial" => false
          }
        ]
      }
    }
  end

  include_examples "license add-on attributes", add_on_name: "self_hosted_dap"

  describe "#add_on" do
    it { expect(add_on_license.add_on).to eq add_on }
  end

  describe "#exclude_classic_duo?" do
    let(:pack) do
      {
        "quantity" => 1,
        "started_on" => Date.current.to_s,
        "expires_on" => (Date.current + 1.year).to_s,
        "purchase_xid" => "C-0000001",
        "trial" => false
      }
    end

    let(:marked_pack) { pack.merge("exclude_classic_duo" => true) }
    let(:expired) { { "started_on" => (Date.current - 2.years).to_s, "expires_on" => (Date.current - 1.year).to_s } }
    let(:restrictions) { { add_on_products: { "self_hosted_dap" => packs } } }

    where(:packs_name, :expected) do
      :marked              | true
      :unmarked            | false
      :string_true         | false
      :marked_and_unmarked | false
      :unmarked_expired    | true
      :marked_expired      | false
      :none                | false
    end

    with_them do
      let(:packs) do
        {
          marked: [marked_pack],
          unmarked: [pack],
          string_true: [pack.merge("exclude_classic_duo" => "true")],
          marked_and_unmarked: [marked_pack, pack],
          unmarked_expired: [marked_pack, pack.merge(expired)],
          marked_expired: [marked_pack.merge(expired), pack],
          none: []
        }.fetch(packs_name)
      end

      it { expect(add_on_license.exclude_classic_duo?).to be(expected) }
    end

    context "when restrictions are nil" do
      let(:restrictions) { nil }

      it { expect(add_on_license.exclude_classic_duo?).to be(false) }
    end
  end
end
