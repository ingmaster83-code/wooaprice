# frozen_string_literal: true
# 우아착한가격 시군구 · 시군구×업종 페이지 설정
require 'json'
require_relative 'hub_common'

module WooaHubSite
  class Generator < Jekyll::Generator
    safe true
    priority :low

    MENU = /['"]menu['"]:\s*(['"])(.*?)\1,\s*['"]price['"]:\s*(['"])(.*?)\3/.freeze

    def generate(site)
      file = File.join(site.source, '_rawdata/goodprice.json')
      return unless File.exist?(file)

      raw = JSON.parse(File.read(file, encoding: 'utf-8')).reject { |r| r['slug'].to_s.empty? }
      items = raw.map do |s|
        menus = menus_of(s['menus'])
        { name: s['storeName'], url: "/store/#{s['slug']}/", sido: s['doShort'], sido_slug: s['doShort'],
          city: s['sigungu'].to_s, cat: s['category'], cat_slug: WooaHub.slugify(s['category']), addr: s['addr'],
          phone: s['tel'], lat: nil, lng: nil,
          extra: menus.first(3).map { |m, p| "#{m} #{WooaHub.comma(p)}원" }.join(' · '), menus: menus, raw: s }
      end

      builder = WooaHub::Builder.new(site, items, conf)
      n = builder.build
      WooaHub.link_regions(site, items, builder, 'do_name')
      Jekyll.logger.info 'HubGenerator:', "시군구·업종 페이지 #{n}개"
    end

    private

    # [[메뉴, 가격(정수)], ...] — 가격이 100원~100만원인 항목만
    def menus_of(value)
      pairs = value.is_a?(Array) ? value.map { |m| [m['menu'], m['price']] } : value.to_s.scan(MENU).map { |m| [m[1], m[3]] }
      pairs.map { |m, p| [m.to_s.strip, p.to_s.delete(',').to_i] }
           .select { |m, p| !m.empty? && p >= 100 && p <= 1_000_000 }
    end

    def conf
      {
        noun: '착한가격업소',
        cat_label: '업종',
        combo_label: ->(cat) { "착한가격 #{cat}" },
        source: '행정안전부 착한가격업소 공공데이터 기준입니다. 가격과 영업 여부는 바뀔 수 있으니 방문 전에 업소에 확인하세요.',
        stats: method(:stats),
        sigungu_faq: method(:sigungu_faq),
        combo_faq: method(:combo_faq)
      }
    end

    # 같은 이름의 메뉴가 3곳 이상일 때 평균·최저가
    def menu_prices(list, limit = 6)
      by = Hash.new { |h, k| h[k] = [] }
      list.each do |i|
        i[:menus].uniq(&:first).each { |m, p| by[m] << [p, i[:name]] }
      end
      by.select { |_, v| v.size >= 3 }.sort_by { |m, v| [-v.size, m] }.first(limit).map do |m, v|
        low = v.min_by(&:first)
        { menu: m, count: v.size, avg: (v.sum(&:first) / v.size.to_f / 100).round * 100, low: low[0], low_name: low[1] }
      end
    end

    def stats(list)
      rows = menu_prices(list)
      return '' if rows.empty?

      lines = rows.map do |r|
        "#{r[:menu]}: 평균 약 #{WooaHub.comma(r[:avg])}원, 최저 #{WooaHub.comma(r[:low])}원 (#{r[:low_name]}) · #{r[:count]}곳 기준"
      end
      %(<ul class="hub-facts">#{lines.map { |l| "<li>#{WooaHub.h(l)}</li>" }.join}</ul>)
    end

    def sigungu_faq(_sido, city, list, cats)
      [
        ["#{city} 착한가격업소는 몇 곳인가요?", "공공데이터 기준 #{list.size}곳입니다. #{cats.first(4).map { |c, n| "#{c} #{n}곳" }.join(', ')}입니다."],
        ['착한가격업소가 무엇인가요?', '가격이 저렴하면서 위생·서비스 등을 평가해 지방자치단체가 지정하는 업소입니다.'],
        ['표시된 가격이 지금도 같나요?', '데이터 기준 시점의 가격이라 달라졌을 수 있습니다. 방문 전에 확인하세요.']
      ]
    end

    def combo_faq(_sido, city, cat, list, _near)
      names = list.first(5).map { |i| i[:name] }.join(', ')
      faq = [["#{city} 착한가격 #{cat} 업소는 몇 곳인가요?", "#{list.size}곳입니다. #{names}#{list.size > 5 ? ' 등' : ''}입니다."]]
      top = menu_prices(list, 1).first
      if top
        faq << ["#{city}에서 #{top[:menu]} 가격은 얼마인가요?",
                "착한가격업소 #{top[:count]}곳 기준 평균 약 #{WooaHub.comma(top[:avg])}원이며, 가장 낮은 곳은 #{top[:low_name]} #{WooaHub.comma(top[:low])}원입니다."]
      end
      faq << ['표시된 가격이 지금도 같나요?', '데이터 기준 시점의 가격이라 달라졌을 수 있습니다. 방문 전에 확인하세요.']
    end
  end
end
