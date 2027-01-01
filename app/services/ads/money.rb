module Ads
  # Meta takes budgets in each currency's smallest unit, using its own offset
  # table, which differs from ISO 4217 (HUF, TWD, and others have offset 1 here).
  # https://developers.facebook.com/documentation/ads-commerce/marketing-api/currencies
  module Money
    OFFSET_ONE = %w[CLP COP CRC HUF ISK IDR JPY KRW PYG TWD VND].freeze
    OFFSET_HUNDRED = %w[
      AED ARS AUD BDT BGN BHD BOB BRL CAD CHF CNY CZK DKK DZD EGP EUR GBP GTQ HKD HNL HRK ILS INR JOD KES LTL LVL
      MOP MXN MYR NGN NIO NOK NZD PEN PHP PKR PLN QAR RON RSD RUB SAR SEK SGD SKK THB TRY UAH USD UYU VEF VES ZAR
    ].freeze

    # Commas are accepted only where they group thousands (1,000 or 1,00,000), so
    # a decimal comma ("10,50") is refused instead of read as 1050.
    GROUPED = /\A(\d{1,3}(,\d{3})+|\d{1,2}(,\d{2})*,\d{3})(\.\d{1,2})?\z/

    module_function

    def supported?(currency)
      OFFSET_ONE.include?(currency.to_s) || OFFSET_HUNDRED.include?(currency.to_s)
    end

    def offset(currency)
      return 1 if OFFSET_ONE.include?(currency.to_s)
      return 100 if OFFSET_HUNDRED.include?(currency.to_s)

      raise ArgumentError, "Unsupported currency #{currency.inspect}"
    end

    # Returns the amount in Meta's minor units, or nil when the text is not an
    # amount this currency can express.
    def to_minor(text, currency)
      value = text.to_s.strip
      value = value.delete(",") if value.match?(GROUPED)
      return unless value.match?(/\A\d{1,12}(\.\d{1,2})?\z/)

      minor = BigDecimal(value) * offset(currency)
      minor.to_i if minor.frac.zero?
    end

    def to_major(minor, currency)
      BigDecimal(minor.to_i) / offset(currency)
    end

    def format(amount, currency)
      precision = OFFSET_ONE.include?(currency.to_s) ? 0 : 2
      "#{currency} #{ActiveSupport::NumberHelper.number_to_delimited(Kernel.format("%.#{precision}f", amount))}"
    end

    def format_minor(minor, currency)
      format(to_major(minor, currency), currency)
    end
  end
end
