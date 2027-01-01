class OptSetting < ApplicationRecord
  BUILTIN_OPT_OUT = [ "stop", "stop all", "unsubscribe", "cancel", "end", "quit", "opt out", "optout" ].freeze
  BUILTIN_OPT_IN = %w[start unstop subscribe].freeze

  belongs_to :project

  before_validation :normalize_keywords

  validates :opt_out_reply, length: { maximum: 1024 }, allow_blank: true
  validates :opt_in_reply, length: { maximum: 1024 }, allow_blank: true
  validate :keywords_present
  validate :keywords_do_not_overlap
  validate :builtin_keywords_remain

  def self.ensure_for!(project)
    find_or_create_by!(project: project) do |setting|
      setting.opt_out_keywords = BUILTIN_OPT_OUT
      setting.opt_in_keywords = BUILTIN_OPT_IN
      setting.opt_out_reply = "You have been opted out and will not receive further messages. Reply START to opt back in."
      setting.opt_in_reply = "You are opted in again. Reply STOP to opt out."
    end
  end

  def opt_out_match?(word)
    opt_out_keywords.include?(word)
  end

  def opt_in_match?(word)
    opt_in_keywords.include?(word)
  end

  private

  def normalize_keywords
    self.opt_out_keywords = clean_keywords(opt_out_keywords)
    self.opt_in_keywords = clean_keywords(opt_in_keywords)
  end

  def clean_keywords(list)
    Array(list).flat_map { |item| item.to_s.split(/[\n,]/) }.map { |item| normalize_word(item) }.reject(&:blank?).uniq
  end

  def normalize_word(text)
    text.to_s.downcase.gsub(/[[:punct:]]/, "").squeeze(" ").strip
  end

  def keywords_present
    errors.add(:opt_out_keywords, "need at least one keyword") if opt_out_keywords.blank?
    errors.add(:opt_in_keywords, "need at least one keyword") if opt_in_keywords.blank?
  end

  def keywords_do_not_overlap
    overlap = opt_out_keywords & opt_in_keywords
    errors.add(:base, "A keyword cannot be both opt-out and opt-in: #{overlap.join(", ")}") if overlap.any?
  end

  def builtin_keywords_remain
    missing_out = BUILTIN_OPT_OUT - opt_out_keywords
    missing_in = BUILTIN_OPT_IN - opt_in_keywords
    errors.add(:opt_out_keywords, "must keep the built-in keywords") if missing_out.any?
    errors.add(:opt_in_keywords, "must keep the built-in keywords") if missing_in.any?
  end
end
