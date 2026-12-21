# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::Stars, feature_category: :groups_and_projects do
  describe '#starred?' do
    it 'determines if user starred a project', :aggregate_failures do
      user = create :user
      stars = described_class.new(user)
      project1 = create(:project, :public)
      project2 = create(:project, :public)

      expect(stars.starred?(project1)).to be_falsey
      expect(stars.starred?(project2)).to be_falsey

      star1 = UsersStarProject.create!(project: project1, user: user)

      expect(stars.starred?(project1)).to be_truthy
      expect(stars.starred?(project2)).to be_falsey

      star2 = UsersStarProject.create!(project: project2, user: user)

      expect(stars.starred?(project1)).to be_truthy
      expect(stars.starred?(project2)).to be_truthy

      star1.destroy!

      expect(stars.starred?(project1)).to be_falsey
      expect(stars.starred?(project2)).to be_truthy

      star2.destroy!

      expect(stars.starred?(project1)).to be_falsey
      expect(stars.starred?(project2)).to be_falsey
    end
  end
end
