class ShoppingBasketPolicy < ApplicationPolicy
  def show?
    user.nil? || user.is_a?(User) && user.customer?
  end

  def add_item?
    show?
  end

  def update_item?
    show?
  end

  def remove_item?
    update_item?
  end
end
