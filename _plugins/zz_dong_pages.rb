# frozen_string_literal: true
# 우아착한가격 읍면동 · 읍면동×업종 페이지 (hub_site.rb 의 시군구 페이지 다음에 실행)
require 'json'
require_relative 'hub_site'

module WooaDongSite
  class Generator < Jekyll::Generator
    safe true
    priority :lowest

    MIN = 3

    def generate(site)
      file = File.join(site.source, '_rawdata/goodprice.json')
      return unless File.exist?(file)

      @site = site
      @hub = WooaHubSite::Generator.new(site.config)
      raw = JSON.parse(File.read(file, encoding: 'utf-8')).reject { |r| r['slug'].to_s.empty? }
      items = raw.filter_map do |s|
        dong = dong_of(s['addr'])
        next unless dong && s['doShort'] != '세종' && WooaHub.valid_city?(s['sigungu'])

        menus = @hub.send(:menus_of, s['menus'])
        { name: s['storeName'], url: "/store/#{s['slug']}/", sido: s['doShort'], city: s['sigungu'], dong: dong,
          cat: s['category'], addr: s['addr'], phone: s['tel'],
          extra: menus.first(3).map { |m, p| "#{m} #{WooaHub.comma(p)}원" }.join(' · '), menus: menus, raw: s }
      end

      tree = items.group_by { |i| [i[:sido], i[:city]] }
      count = 0
      tree.each do |(sido, city), list|
        dongs = list.group_by { |i| i[:dong] }.select { |_, v| v.size >= MIN }
        next if dongs.empty?

        dongs.each do |dong, sub|
          dong_page(sido, city, dong, sub, dongs)
          count += 1
          sub.group_by { |i| i[:cat] }.each do |cat, s2|
            next if s2.size < MIN

            cat_page(sido, city, dong, cat, s2, sub, dongs)
            count += 1
          end
        end
        link_city(sido, city, dongs)
      end
      Jekyll.logger.info 'DongGenerator:', "읍면동 페이지 #{count}개"
    end

    private

    def dong_of(addr)
      a = addr.to_s
      m = a.match(/\(([가-힣]+[0-9]*(?:동|읍|면))(?=[,)\s])/)
      return m[1] if m && m[1].length >= 2 && m[1] !~ /\A(상가|아파트)/

      a.split[1, 4].to_a.find { |x| x =~ /\A[가-힣]{2,}[0-9]*(읍|면|동)\z/ && x !~ /(상가|아파트|빌딩|타운)/ }
    end

    def h(s)
      WooaHub.h(s)
    end

    def city_url(sido, city)
      "/region/#{sido}/#{WooaHub.slugify(city)}/"
    end

    def dong_url(sido, city, dong)
      "/dong/#{sido}/#{WooaHub.slugify(city)}/#{WooaHub.slugify(dong)}/"
    end

    def cat_url(sido, city, dong, cat)
      "#{dong_url(sido, city, dong)}#{WooaHub.slugify(cat)}/"
    end

    def link_city(sido, city, dongs)
      page = @site.pages.find { |p| p.url == city_url(sido, city) }
      return unless page

      chips = WooaHub.chips(dongs.sort_by { |d, v| [-v.size, d] }.map { |d, v| [d, v.size, dong_url(sido, city, d)] })
      page.content = "#{page.content}<div class=\"hub-section\"><h2>#{h(city)} 동네별 착한가격업소</h2>#{chips}</div>"
    end

    def crumb(sido, city, *rest)
      s = +%(<nav class="breadcrumb"><a href="/">홈</a><span>›</span><a href="/region/#{h(sido)}/">#{h(sido)}</a><span>›</span><a href="#{h(city_url(sido, city))}">#{h(city)}</a>)
      rest.each { |label, url| s << '<span>›</span>' << (url ? %(<a href="#{h(url)}">#{h(label)}</a>) : "<span>#{h(label)}</span>") }
      s << '</nav>'
    end

    def grid(list)
      "<div class=\"hub-grid\">#{list.map { |i| WooaHub.card(i) }.join}</div>"
    end

    def section(title, inner)
      "<div class=\"hub-section\"><h2>#{h(title)}</h2>#{inner}</div>"
    end

    def note
      '<p class="hub-note">행정안전부 착한가격업소 공공데이터 기준입니다. 동네는 주소에 적힌 읍면동으로 나눴습니다. 가격과 영업 여부는 방문 전에 업소에 확인하세요.</p>'
    end

    def add(url, title, desc, body)
      @site.pages << WooaHub::Page.new(@site, url[1..-2], title, desc[0, 155], body)
    end

    def price_line(list)
      top = @hub.send(:menu_prices, list, 1).first
      return nil unless top

      "#{top[:menu]} 가격은 #{top[:count]}곳 평균 약 #{WooaHub.comma(top[:avg])}원, 가장 싼 곳은 #{top[:low_name]}(#{WooaHub.comma(top[:low])}원)입니다."
    end

    def dong_page(sido, city, dong, list, dongs)
      cats = WooaHub.tally(list.map { |i| i[:cat] })
      lead = "#{sido} #{city} #{dong}의 착한가격업소는 #{list.size}곳입니다. #{cats.map { |c, n| "#{c} #{n}곳" }.join(', ')}입니다."
      line = price_line(list)
      lead += " #{line}" if line
      body = crumb(sido, city, [dong, nil])
      body << %(<div class="hub-header"><h1>#{h(dong)} 착한가격업소</h1><p>#{h(sido)} #{h(city)} · 총 #{list.size}곳</p></div>)
      body << %(<p class="hub-lead">#{h(lead)}</p>) << WooaHub::AD
      if cats.any? { |_, n| n >= MIN }
        body << section("#{dong} 업종별", WooaHub.chips(cats.map { |c, n| [c, n, n >= MIN ? cat_url(sido, city, dong, c) : nil] }))
      end
      body << @hub.send(:stats, list)
      cats.each do |c, n|
        body << section("#{c} #{n}곳", grid(list.select { |i| i[:cat] == c }.sort_by { |i| i[:name].to_s }))
      end
      others = dongs.reject { |d, _| d == dong }.sort_by { |d, v| [-v.size, d] }.map { |d, v| [d, v.size, dong_url(sido, city, d)] }
      body << section("#{city} 다른 동네", WooaHub.chips(others)) unless others.empty?
      body << WooaHub.faq([
                            ["#{dong} 착한가격업소는 몇 곳인가요?", "공공데이터 기준 #{list.size}곳입니다. #{list.first(5).map { |i| i[:name] }.join(', ')}#{list.size > 5 ? ' 등' : ''}이 있습니다."],
                            ['착한가격업소가 무엇인가요?', '가격이 저렴하면서 위생·서비스 등을 평가해 지방자치단체가 지정하는 업소입니다.']
                          ])
      body << note
      add(dong_url(sido, city, dong), "#{city} #{dong} 착한가격업소 #{list.size}곳 - 메뉴·가격 (#{sido})",
          "#{sido} #{city} #{dong} 착한가격업소 #{list.size}곳의 메뉴와 가격. #{list.first(3).map { |i| i[:name] }.join(', ')}.", body)
    end

    def cat_page(sido, city, dong, cat, list, dong_list, dongs)
      list = list.sort_by { |i| i[:name].to_s }
      lead = "#{sido} #{city} #{dong}의 착한가격 #{cat} 업소는 #{list.size}곳입니다. #{list.first(3).map { |i| i[:name] }.join(', ')} 등이 있습니다."
      line = price_line(list)
      lead += " #{line}" if line
      body = crumb(sido, city, [dong, dong_url(sido, city, dong)], [cat, nil])
      body << %(<div class="hub-header"><h1>#{h(dong)} 착한가격 #{h(cat)}</h1><p>#{h(sido)} #{h(city)} · 총 #{list.size}곳</p></div>)
      body << %(<p class="hub-lead">#{h(lead)}</p>) << WooaHub::AD << @hub.send(:stats, list) << section("#{cat} #{list.size}곳", grid(list))
      rest = WooaHub.tally(dong_list.map { |i| i[:cat] }).reject { |c, _| c == cat }
      body << section("#{dong} 다른 업종", WooaHub.chips(rest.map { |c, n| [c, n, n >= MIN ? cat_url(sido, city, dong, c) : dong_url(sido, city, dong)] })) unless rest.empty?
      near = dongs.reject { |d, _| d == dong }.filter_map do |d, v|
        n = v.count { |i| i[:cat] == cat }
        [d, n, cat_url(sido, city, d, cat)] if n >= MIN
      end
      body << section("#{city} 다른 동네 #{cat}", WooaHub.chips(near)) unless near.empty?
      body << note
      add(cat_url(sido, city, dong, cat), "#{city} #{dong} 착한가격 #{cat} #{list.size}곳 - 가격 비교",
          "#{sido} #{city} #{dong} 착한가격 #{cat} #{list.size}곳의 메뉴와 가격. #{list.first(3).map { |i| i[:name] }.join(', ')}.", body)
    end
  end
end
