# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Packages::Swift::Package, feature_category: :package_registry do
  it { is_expected.to be_a Packages::Package }

  describe 'validations' do
    describe '#name' do
      # The identifier is `scope.name`, and each half has its own rules in
      # sections 3.6.1 and 3.6.2 of the registry specification.
      it { is_expected.to allow_value('mona.LinkedList').for(:name) }
      it { is_expected.to allow_value('mona.Linked_List').for(:name) }
      it { is_expected.to allow_value('mo-na.Linked-List').for(:name) }
      it { is_expected.to allow_value('MONA.LINKEDLIST').for(:name) }

      it { is_expected.not_to allow_value('LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mona.LinkedList.extra').for(:name) }
      it { is_expected.not_to allow_value('-mona.LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mona-.LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mo--na.LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mo_na.LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mona._LinkedList').for(:name) }
      it { is_expected.not_to allow_value('mona.Linked__List').for(:name) }
      it { is_expected.not_to allow_value("mona.#{'a' * 101}").for(:name) }
      it { is_expected.not_to allow_value("#{'a' * 40}.LinkedList").for(:name) }
    end

    describe '#version' do
      it { is_expected.to allow_value('1.0.0').for(:version) }
      it { is_expected.to allow_value('1.0.0-beta.1').for(:version) }

      it { is_expected.not_to allow_value('1.0').for(:version) }
      it { is_expected.not_to allow_value('v1.0.0').for(:version) }
    end
  end

  describe 'associations' do
    it { is_expected.to have_one(:swift_metadatum).inverse_of(:package).class_name('Packages::Swift::Metadatum') }
  end
end
