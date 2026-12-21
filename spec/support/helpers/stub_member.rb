# frozen_string_literal: true

module StubMember
  def self.included(_base)
    Member.prepend(StubbedMember::Member)
    ProjectMember.prepend(StubbedMember::ProjectMember)
  end
end
