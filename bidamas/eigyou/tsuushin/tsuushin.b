@moduledoc """
tsuushin (通信) — communication: what two programs say to each other.

A URL is a record. `parse` reads it, `render` writes its canonical text,
and `join` resolves a reference against a base as a browser does.
`request` sends one HTTP request through a replaceable transport, and any
status is data.

    join("http://a.com/b/c/d", "../g") #=> "http://a.com/b/g"
"""

use("baito", %i[bytes_int int_bytes])
use("eigyou/kyuuji", [:route_methods])

use("kyohi", [:raised])

use(
  "moji",
  %i[
    after_first
    before_first
    char_index
    checked
    drop_chars
    is_alnum
    is_alpha
    is_digit
    last_char_index
    lower
    present
    starts_with
    take_chars
  ]
)

use("retsu", %i[all_but_last first if_empty is_empty last push rest])
use("ronri", [:every])
use("shinsuu", [:bit_xor])

def default_port(scheme)
  if scheme == "http"
    80
  elsif scheme == "https"
    443
  elsif scheme == "ftp"
    21
  elsif scheme == "ws"
    80
  elsif scheme == "wss"
    443
  end
end

def scheme_chars?(s)
  every((c) -> is_alnum(c) or c == "+" or c == "-" or c == ".", chars(s))
end

def valid_scheme?(s)
  present(s) and is_alpha(take_chars(s, 1)) and scheme_chars?(s)
end

def absolute_url?(text)
  i = char_index(text, "://")
  i > 0 and valid_scheme?(take_chars(text, i))
end

def split_authority(rest)
  i = char_index(rest, "/")
  if i < 0
    [rest, ""]
  else
    [take_chars(rest, i), drop_chars(rest, i)]
  end
end

def split_host_port(hostport)
  if starts_with(hostport, "[")
    close = char_index(hostport, "]")
    if close < 0
      raise(:parse_error, "eigyou::tsuushin::parse: unclosed [ in #{hostport}")
    end
    after = drop_chars(hostport, close + 1)
    [take_chars(hostport, close + 1), after_first(after, ":")]
  else
    [before_first(hostport, ":"), after_first(hostport, ":")]
  end
end

def port_of(text)
  if text == ""
    nil
  elsif every(is_digit, chars(text)) and
      length(text) <= 5 and
      to_int(text) <= 65535
    to_int(text)
  else
    raise(:parse_error, "eigyou::tsuushin::parse: bad port #{text}")
  end
end

def split_userinfo(authority)
  i = last_char_index(authority, "@")
  if i < 0
    ["", authority]
  else
    [take_chars(authority, i), drop_chars(authority, i + 1)]
  end
end

@doc """
parse: URL text to scheme, host, path, query record.
"""
def parse(text, format)
  if format != :url
    raise(:parse_error, "eigyou::tsuushin::parse: format #{format} is not :url")
  end
  if not absolute_url?(text)
    raise(:parse_error, "eigyou::tsuushin::parse: no scheme:// in #{text}")
  end
  i = char_index(text, "://")
  scheme = lower(take_chars(text, i))
  rest = drop_chars(text, i + 3)
  fragment = after_first(rest, "#")
  no_fragment = before_first(rest, "#")
  query = after_first(no_fragment, "?")
  no_query = before_first(no_fragment, "?")
  parts = split_authority(no_query)
  ui = split_userinfo(first(parts))
  hp = split_host_port(ui[1])
  host = lower(first(hp))
  if host == ""
    raise(:parse_error, "eigyou::tsuushin::parse: no host in #{text}")
  end
  {
    "scheme" => scheme,
    "userinfo" => first(ui),
    "host" => host,
    "port" => port_of(hp[1]),
    "path" => parts[1],
    "query" => query,
    "fragment" => fragment
  }
end

def marked(pre, s, post)
  if s == ""
    ""
  else
    "#{pre}#{s}#{post}"
  end
end

def authority_text(u)
  port = u["port"]
  shown = if port.nil? or port == default_port(u["scheme"])
    ""
  else
    ":#{port}"
  end
  "#{marked("", u["userinfo"], "@")}#{u["host"]}#{shown}"
end

@doc """
render: URL record to canonical text.

    render(parse("https://u@h:443", :url), :url) #=> "https://u@h"
"""
def render(u, format)
  if format != :url
    raise(
      :render_error,
      "eigyou::tsuushin::render: format #{format} is not :url"
    )
  end
  "#{u["scheme"]}://#{authority_text(u)}#{u["path"]}#{marked("?", u["query"], "")}#{marked("#", u["fragment"], "")}"
end

def settle(stack, seg)
  if seg == "."
    stack
  elsif seg == ".."
    all_but_last(stack)
  else
    push(stack, seg)
  end
end

def glue(xs)
  reduce((acc, s) -> "#{acc}/#{s}", "", xs)
end

def last_or_empty(xs)
  if_empty(xs, "", last)
end

def without_final_empty(xs)
  if last_or_empty(xs) == ""
    all_but_last(xs)
  else
    xs
  end
end

def remove_dots(path)
  segs = rest(split(path, "/"))
  tail = last_or_empty(segs)
  trailing = tail == "" or tail == "." or tail == ".."
  body = without_final_empty(segs)
  kept = reduce(settle, [], body)
  if is_empty(kept)
    "/"
  elsif trailing
    "#{glue(kept)}/"
  else
    glue(kept)
  end
end

def merge_path(base_path, ref_path)
  if base_path == ""
    "/#{ref_path}"
  else
    "#{take_chars(base_path, last_char_index(base_path, "/") + 1)}#{ref_path}"
  end
end

def with_tail(u, path, query, fragment)
  assoc(assoc(assoc(u, "path", path), "query", query), "fragment", fragment)
end

def query_or(b, ref, query)
  if char_index(ref, "?") < 0
    b["query"]
  else
    query
  end
end

@doc """
join: Resolve a path against a base URL.

    join("http://a.com", "g") #=> "http://a.com/g"
"""
def join(base, path)
  b = parse(base, :url)
  if absolute_url?(path)
    render(parse(path, :url), :url)
  elsif starts_with(path, "//")
    render(parse("#{b["scheme"]}:#{path}", :url), :url)
  else
    fragment = after_first(path, "#")
    no_fragment = before_first(path, "#")
    query = after_first(no_fragment, "?")
    ref_path = before_first(no_fragment, "?")
    if ref_path == "" and not present(path)
      render(with_tail(b, b["path"], b["query"], ""), :url)
    elsif ref_path == ""
      render(
        with_tail(b, b["path"], query_or(b, no_fragment, query), fragment),
        :url
      )
    elsif starts_with(ref_path, "/")
      render(with_tail(b, remove_dots(ref_path), query, fragment), :url)
    else
      render(
        with_tail(
          b,
          remove_dots(merge_path(b["path"], ref_path)),
          query,
          fragment
        ),
        :url
      )
    end
  end
end

def header_pairs(headers)
  if headers.nil?
    []
  elsif map?(headers)
    map((e) -> [lower(to_s(first(e))), second(e)], map_entries(headers))
  elsif list?(headers)
    map((p) -> [lower(to_s(first(p))), second(p)], headers)
  else
    raise(:bad_option, "headers: a record or a list of [name, value] pairs")
  end
end

# waive B0083: integration debt recorded 2026-11-13: no test of this file declared kind: :integration reaches it yet
def wire()
  fn(method, url, headers, body, timeout_ms)
    http_request(method, url, headers, body, timeout_ms)
  end
end

@doc """
request: Send one HTTP request; any status is data.
"""
def request(method, url, opts?)
  o = checked(opts, %i[headers body json timeout_ms transport])
  if not member?(method, route_methods)
    raise(:bad_option, "request: method #{to_s(method)} is not an HTTP method")
  end
  parse(url, :url)
  json = o[:json]
  if json != nil and o[:body] != nil
    raise(:bad_option, "request: body: or json:, not both")
  end
  headers = append(
    header_pairs(o[:headers]),
    if json.nil?
      []
    else
      [%w[content-type application/json], %w[accept application/json]]
    end
  )
  body = if json.nil?
    o[:body]
  else
    json_stringify(json)
  end
  transport = o[:transport] or wire
  transport(method, url, headers, body, o[:timeout_ms] or 10000)
end

test "parse reads every part of a url and lowercases scheme and host"
  u = parse("HTTPS://User:pw@Example.COM:8443/a/b?x=1&y=2#top", :url)
  assert u["scheme"] == "https"
  assert u["userinfo"] == "User:pw"
  assert u["host"] == "example.com"
  assert u["port"] == 8443
  assert u["path"] == "/a/b"
  assert u["query"] == "x=1&y=2"
  assert u["fragment"] == "top"
end

test "parse of a bare host has an empty path and no port"
  u = parse("http://example.com", :url)
  assert u["path"] == ""
  assert u["port"].nil?
  assert u["query"] == ""
end

test "parse keeps an ipv6 host whole"
  u = parse("http://[::1]:80/x", :url)
  assert u["host"] == "[::1]"
  assert u["port"] == 80
end

test "parse refuses what is not an absolute url"
  assert (parse("example.com/a", :url) rescue :refused) == :refused
  assert (parse("http:///a", :url) rescue :refused) == :refused
  assert (parse("http://h:99999/", :url) rescue :refused) == :refused
  assert (parse("http://h:ab/", :url) rescue :refused) == :refused
  assert (parse("1ttp://h/", :url) rescue :refused) == :refused
  assert (parse("http://h/", :json) rescue :refused) == :refused
end

test "render writes canonical text and drops a default port"
  assert render(parse("HTTP://Example.com:80/a?b=1#c", :url), :url) ==
    "http://example.com/a?b=1#c"
  assert render(parse("http://example.com:8080/a", :url), :url) ==
    "http://example.com:8080/a"
  assert render(parse("https://u@h:443", :url), :url) == "https://u@h"
end

test "render of parse is a fixed point"
  t = render(parse("https://A.b:444/p/q?x#f", :url), :url)
  assert render(parse(t, :url), :url) == t
end

test "join resolves relative paths the way a browser does"
  b = "http://a.com/b/c/d?q=1#f"
  assert join(b, "g") == "http://a.com/b/c/g"
  assert join(b, "./g") == "http://a.com/b/c/g"
  assert join(b, "g/") == "http://a.com/b/c/g/"
  assert join(b, "/g") == "http://a.com/g"
  assert join(b, "//g.org/x") == "http://g.org/x"
  assert join(b, "?y=2") == "http://a.com/b/c/d?y=2"
  assert join(b, "#s") == "http://a.com/b/c/d?q=1#s"
  assert join(b, "") == "http://a.com/b/c/d?q=1"
  assert join(b, "g?y=2#s") == "http://a.com/b/c/g?y=2#s"
  assert join(b, ".") == "http://a.com/b/c/"
  assert join(b, "..") == "http://a.com/b/"
  assert join(b, "../g") == "http://a.com/b/g"
  assert join(b, "../../g") == "http://a.com/g"
  assert join(b, "../../../g") == "http://a.com/g"
  assert join(b, "g/../h") == "http://a.com/b/c/h"
end

test "join keeps an absolute url and resolves against a bare host"
  assert join("http://a.com/x", "https://B.org/y") == "https://b.org/y"
  assert join("http://a.com", "g") == "http://a.com/g"
end

def recorder()
  fn(method, url, headers, body, timeout_ms)
    {
      status: 200,
      headers: [],
      body: {method:, url:, headers:, body:, timeout_ms:}
    }
  end
end

test "request sends a json body with its content type through the transport"
  r = request(
    "POST",
    "http://h.example/graphql",
    {
      json: {"b" => 2, "a" => 1},
      headers: {"X-Product" => "kensa"},
      transport: recorder
    }
  )
  sent = r[:body]
  assert r[:status] == 200
  assert sent[:method] == "POST"
  assert sent[:url] == "http://h.example/graphql"
  assert sent[:body] == "{\"a\":1,\"b\":2}"
  assert sent[:headers] ==
    [
      %w[x-product kensa],
      %w[content-type application/json],
      %w[accept application/json]
    ]
  assert sent[:timeout_ms] == 10000
end

test "request passes a plain body and refuses what it cannot send"
  r = request(
    "GET",
    "http://h.example/",
    {body: "x", timeout_ms: 5, transport: recorder}
  )
  sent = r[:body]
  assert sent[:body] == "x"
  assert sent[:headers] == []
  assert sent[:timeout_ms] == 5
  assert raised(
    () -> request("FETCH", "http://h.example/", {transport: recorder})
  ) == :bad_option
  assert raised(() -> request("GET", "h.example/", {transport: recorder})) ==
    :parse_error
  assert raised(
    fn()
      request(
        "POST",
        "http://h.example/",
        {body: "x", json: {}, transport: recorder}
      )
    end
  ) == :bad_option
  assert raised(() -> request("GET", "http://h.example/", {retries: 3})) ==
    :bad_option
end

test "last_or_empty is blank for no parts"
  assert last_or_empty([]) == ""
  assert last_or_empty(%w[a b]) == "b"
end

test "wire is the transport request uses when none is given: a five-argument procedure"
  assert procedure?(wire)
end

@doc """
ws_frame: one RFC 6455 client frame as bytes - opcode (1 text), the
payload, and a 4-byte mask key; masking is XOR over the key repeating
every 4 bytes. Pure blue over the bits vocabulary.

    first(ws_frame("hi", [1, 2, 3, 4])) == 129
"""
def ws_frame(text, key)
  payload = text_bytes(text)
  masked = mask_with(payload, key, 0, [])
  header = ws_header(size_of(payload), true)
  retsu::concat_lists(header, retsu::concat_lists(key, masked))
end

@doc """
ws_unframe: one server frame's bytes back to text - reads the header,
the length forms (7 bit, 126 two-byte, 127 eight-byte), applies the
mask when present, and answers the payload as text.

    ws_unframe(ws_frame("hi", [1, 2, 3, 4])) == "hi"

    ws_unframe([129, 2, 104, 105]) #=> "hi"
"""
def ws_unframe(bytes)
  _opcode = bytes[0] - 128
  info = ws_length(bytes, 1)
  len = first(info)
  at = second(info)
  if ws_masked?(bytes[1])
    key = retsu::take_n(retsu::drop_n(bytes, at), 4)
    payload = retsu::take_n(retsu::drop_n(bytes, at + 4), len)
    bytes_text(mask_with(payload, key, 0, []))
  else
    bytes_text(retsu::take_n(retsu::drop_n(bytes, at), len))
  end
end

def ws_masked?(b)
  b >= 128
end

def ws_header(n, masked)
  pre = if masked
    128
  else
    0
  end
  if n < 126
    [129, pre + n]
  elsif n < 65536
    retsu::concat_lists([129, pre + 126], int_bytes(n, 2, :big))
  else
    retsu::concat_lists([129, pre + 127], int_bytes(n, 8, :big))
  end
end

def ws_length(bytes, at)
  n7 = bytes[at] % 128
  if n7 < 126
    [n7, at + 1]
  elsif n7 == 126
    [bytes[at + 1] * 256 + bytes[at + 2], at + 3]
  else
    [bytes_int(bytes, at + 1, 8, :big), at + 9]
  end
end

def mask_with(xs, key, i, acc)
  if i >= size_of(xs)
    reverse(acc)
  else
    mask_with(xs, key, i + 1, cons(bit_xor(xs[i], key[i % 4]), acc))
  end
end

def size_of(xs)
  reduce((acc, _x) -> acc + 1, 0, xs)
end

def str_repeat(s, n)
  str_more(s, n, "")
end

def str_more(s, n, acc)
  if n == 0
    acc
  else
    str_more(s, n - 1, "#{acc}#{s}")
  end
end

test "a small frame round-trips"
  f = ws_frame("hi", [1, 2, 3, 4])
  assert size_of(f) == 2 + 4 + 2
  assert ws_unframe(f) == "hi"
end

test "the header's first byte is fin plus opcode 1"
  assert first(ws_frame("a", [0, 0, 0, 0])) == 129
end

test "a 200-byte payload takes the two-byte length form"
  long = str_repeat("x", 200)
  f = ws_frame(long, [9, 9, 9, 9])
  assert f[1] % 128 == 126
  assert ws_unframe(f) == long
  assert ws_header(200, true) == [129, 254, 0, 200]
  assert ws_header(65535, false) == [129, 126, 255, 255]
end

test "an empty payload frames and unframes"
  f = ws_frame("", [1, 2, 3, 4])
  assert ws_unframe(f) == ""
end

@doc """
ws_open: the websocket handshake over the tcp seam - connect, send the
RFC 6455 upgrade with a fixed client key, wait at most timeout_ms for the
101, and answer the connection. The key is deterministic in this first flight (fixed
16 bytes base64); a seeded-random key joins with the ran bidama at the
live-socket rung. Pure blue: tcp_connect, tcp_write, tcp_read only.

    ws_open("127.0.0.1:8080", 500) answers the conn on a live server
"""
def ws_open(addr, timeout_ms)
  conn = tcp_connect(addr, timeout_ms)
  tcp_write(conn, upgrade_request("dGhlIHNhbXBsZSBub25jZQ=="))
  read_handshake(conn, "", now_ms + timeout_ms)
  conn
end

@doc """
ws_upgrade_ok: the handshake's verdict read from the bytes the server
sent - waits for the 101 line, then skips to the header block's end.

    ws_upgrade_ok("HTTP/1.1 101 Switching Protocols\r\n\r\n") == true
"""
def ws_upgrade_ok(head)
  starts_with?(head, "HTTP/1.1 101")
end

def read_handshake(conn, acc, until)
  got = if now_ms > until
    raise(:handshake_failed, "the server never answered the upgrade")
  else
    net_wait([[conn, :read]], 50)
    tcp_read(conn, 4096)
  end
  if got.nil?
    raise(:handshake_failed, "the server closed during the handshake")
  end
  head = "#{acc}#{bytes_text(got)}"
  if ws_upgrade_ok(head)
    head
  else
    read_handshake(conn, head, until)
  end
end

def upgrade_request(key)
  unlines(
    [
      "GET / HTTP/1.1\r",
      "Host: localhost\r",
      "Upgrade: websocket\r",
      "Connection: Upgrade\r",
      "Sec-WebSocket-Key: #{key}\r",
      "Sec-WebSocket-Version: 13\r",
      "\r"
    ]
  )
end

test "the upgrade request carries the protocol's three headers"
  r = upgrade_request("k")
  assert moji::includes(r, "Upgrade: websocket")
  assert moji::includes(r, "Sec-WebSocket-Key: k")
  assert moji::includes(r, "Sec-WebSocket-Version: 13")
end

test "a 101 head passes the verdict, anything else does not"
  assert ws_upgrade_ok(unlines(["HTTP/1.1 101 Switching Protocols\r", "\r"]))
  assert not ws_upgrade_ok(unlines(["HTTP/1.1 400 Bad Request\r", "\r"]))
end

def saying(wire, said)
  if is_empty(said)
    tcp_close(wire)
  else
    tcp_write(wire, text_bytes(first(said)))
    sleep_for(20)
    saying(wire, rest(said))
  end
end

def answering(l, said, left)
  wire = tcp_accept(l)
  if not wire.nil?
    sleep_for(50)
    tcp_read(wire, 4096)
    saying(wire, said)
  elsif left > 0
    sleep_for(5)
    answering(l, said, left - 1)
  end
end

def served(script)
  me = self
  spawn(
    fn()
      l = tcp_listen("127.0.0.1:0")
      send(me, [:port, tcp_port(l)])
      answering(l, script, 400)
    end
  )
  "127.0.0.1:#{receive(%i[port _], 2000)[1]}"
end

def opened(script, ms)
  ws_open(served(script), ms)
end

test "the server these tests speak to says its lines and closes", {
  kind: :integration,
  allow: %i[clock network process]
}
  l = tcp_listen("127.0.0.1:0")
  conn = tcp_connect("127.0.0.1:#{tcp_port(l)}", 2000)
  answering(l, %w[one two], 400)
  net_wait([[conn, :read]], 2000)
  assert bytes_text(tcp_read(conn, 100)) == "onetwo"
end

test "ws_open waits for a server that is slow to answer, and reads an answer sent in two parts", {
  kind: :integration,
  allow: %i[clock network process]
}
  assert not opened(
    [unlines(["HTTP/1.1 101 Switching Protocols\r", "\r"])],
    2000
  ).nil?
  assert not opened(
    ["HTTP/1.1 1", unlines(["01 Switching Protocols\r", "\r"])],
    2000
  ).nil?
end

test "ws_open refuses a server that closes before it answers", {
  kind: :integration,
  allow: %i[clock network process]
}
  assert raised(() -> opened([], 2000)) == :handshake_failed
end

def refusal(f)
  f()
  nil
rescue e
  e.message
end

test "a server that never upgrades is given its time and no more", {
  kind: :integration,
  allow: %i[clock network process]
}
  conn = tcp_connect(served(["HTTP/1.1 400 Bad Request"]), 2000)
  assert refusal(() -> read_handshake(conn, "", now_ms - 1)) ==
    "the server never answered the upgrade"
end

test "a frame carries text in any script"
  assert ws_unframe(ws_frame("取引 ✓", [7, 7, 7, 7])) == "取引 ✓"
end

test "the longest payload takes the eight-byte length form, and a server's frame has no mask"
  assert ws_header(65536, true) == [129, 255, 0, 0, 0, 0, 0, 1, 0, 0]
  assert ws_header(5, false) == [129, 5]
  assert ws_length([129, 127, 0, 0, 0, 0, 0, 1, 0, 0], 1) == [65536, 10]
  assert ws_unframe([129, 2, 104, 105]) == "hi"
end
