# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'exist_in_database', feature_category: :database do
  let_it_be(:project) { create(:project) }

  context 'when the row exists' do
    it { expect(project).to exist_in_database }

    it 'fails the negated expectation with a message' do
      expect { expect(project).not_to exist_in_database }
        .to raise_error(RSpec::Expectations::ExpectationNotMetError,
          "expected Project with id #{project.id} not to exist in the database")
    end
  end

  context 'when the row is deleted' do
    let(:user) { create(:user) }

    before do
      User.delete(user.id)
    end

    it { expect(user).not_to exist_in_database }

    it 'fails the expectation with a message' do
      expect { expect(user).to exist_in_database }
        .to raise_error(RSpec::Expectations::ExpectationNotMetError,
          "expected User with id #{user.id} to exist in the database")
    end
  end

  context 'when the model has a composite primary key', if: Gitlab.ee? do
    let(:label_link) { create(:vulnerability_label_link) }

    it { expect(label_link).to exist_in_database }

    it 'does not match after the row is deleted' do
      label_link.delete

      expect(label_link).not_to exist_in_database
    end
  end

  context 'when the record is not persisted' do
    it 'raises an error' do
      expect { expect(build(:user)).to exist_in_database }
        .to raise_error(ArgumentError, 'User record is not persisted')
    end
  end
end
