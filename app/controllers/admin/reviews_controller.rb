module Admin
  class ReviewsController < BaseController
    def index
      @query = params[:q].to_s.strip
      @reviews = Search::Filter.reviews(
        Review.includes(:user, :order, :reviewable).order(created_at: :desc),
        @query
      ).limit(100)
      @reviews = policy_scope(@reviews)
    end

    def destroy
      review = Review.find(params[:id])
      review.destroy!
      redirect_to admin_reviews_path, notice: "Review removed."
    end
  end
end
