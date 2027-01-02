function [scs_m,ok,msg]=scicos_arrange(scs_m)
// Moves the blocks of a diagram and draws again its links. Blocks are put in
// columns, from left to right following the signals; feedback links go back.
// Blocks with only activation links (clocks) are put above the blocks they
// activate. A free text follows its closest block. Connections are not
// changed. Super blocks are not entered.
//
// If ok is false the diagram is returned unchanged and msg says why.
//
// Copyright (C) 2027 Jean-Philippe Chancelier (Enpc)
// GPL v2 or later

  ok = %f; msg = '';
  splits = ['SPLIT_f','CLKSPLIT_f','BUSSPLIT','IMPSPLIT_f'];
  n = length(scs_m.objs);
  blocks = []; id = zeros(1,n);
  for k=1:n
    o = scs_m.objs(k);
    if o.type=='Link' then
      if o.ct(2)==2 then msg = 'implicit links are not handled'; return; end
      if o.from(3)<>0 then msg = 'a link starts from an input port'; return; end
    elseif o.type=='Block' then
      if or(o.gui==splits) then
        if o.gui=='CLKSPLIT_f' then out = o.graphics.peout; else out = o.graphics.pout; end
        if size(find(out<>0),'*')<>2 then msg = 'a split is not fully connected'; return; end
      elseif o.gui<>'TEXT_f' then
        blocks = [blocks, k]; id(k) = size(blocks,'*');
      end
    end
  end
  nb = size(blocks,'*');
  if nb<2 then ok = %t; return; end

  // edges: [source, output port, destination, input port, type]
  edges = zeros(0,5);
  for k=1:n
    lk = scs_m.objs(k);
    if lk.type<>'Link' || id(lk.from(1))==0 then continue; end
    todo = k;
    while ~isempty(todo)
      l = scs_m.objs(todo(1)); todo(1) = [];
      o = scs_m.objs(l.to(1));
      if id(l.to(1))<>0 then
        edges = [edges; id(lk.from(1)), lk.from(2), id(l.to(1)), l.to(2), lk.ct(2)];
      elseif lk.ct(2)==-1 then
        out = o.graphics.peout; todo = [todo, out(out<>0)'];
      else
        out = o.graphics.pout; todo = [todo, out(out<>0)'];
      end
    end
  end

  // size and port positions relative to the origin of each block
  sz = zeros(nb,2); ey = zeros(1,size(edges,'r')); iy = ey;
  objs = list();
  for i=1:nb
    o = scs_m.objs(blocks(i));
    o.graphics.flip = %t;
    o.graphics.orig = [0,0];
    objs(i) = o;
    box = arrange_box(o);
    sz(i,:) = [box(3)-box(1), box(4)-box(2)];
  end
  for e=1:size(edges,'r')
    if edges(e,5)<>-1 then
      p = reroute_port(objs(edges(e,1)),edges(e,2),edges(e,5),0); ey(e) = p(2);
      p = reroute_port(objs(edges(e,3)),edges(e,4),edges(e,5),1); iy(e) = p(2);
    end
  end

  // blocks linked by signals go in columns, the others are activation blocks
  D = find(edges(:,5)<>-1); D = matrix(D,1,size(D,'*'));
  data = zeros(1,nb);
  for e=D do data(edges(e,1)) = 1; data(edges(e,3)) = 1; end
  if isempty(find(data)) then msg = 'no signal link'; return; end

  // break the cycles: depth first search, starting from the sources
  nin = zeros(1,nb);
  for e=D do nin(edges(e,3)) = nin(edges(e,3)) + 1; end
  back = zeros(1,size(edges,'r')); state = zeros(1,nb); topo = [];
  for s=[find(data<>0 & nin==0), find(data)]
    if state(s)<>0 then continue; end
    stack = s; state(s) = 1;
    while ~isempty(stack)
      v = stack($); next = 0;
      for e=D
        if edges(e,1)<>v || back(e)<>0 then continue; end
        w = edges(e,3);
        if state(w)==1 then back(e) = 1;
        elseif state(w)==0 then next = w; break; end
      end
      if next==0 then
        stack($) = []; state(v) = 2; topo = [v, topo];
      else
        state(next) = 1; stack = [stack, next];
      end
    end
  end
  F = D(back(D)==0); F = matrix(F,1,size(F,'*'));
  rank = zeros(1,nb);
  for v=topo
    for e=F do if edges(e,1)==v then rank(edges(e,3)) = max(rank(edges(e,3)), rank(v)+1); end; end
  end
  // sources close to what they feed
  for v=topo($:-1:1)
    r = [];
    for e=F do if edges(e,1)==v then r = [r, rank(edges(e,3))]; end; end
    hasin = %f;
    for e=F do if edges(e,3)==v then hasin = %t; end; end
    if ~hasin && ~isempty(r) then rank(v) = min(r)-1; end
  end
  nr = max(rank(find(data)))+1;

  // order in the columns: barycenter of the neighbours (top first)
  cols = list();
  for r=1:nr do cols(r) = find(data<>0 & rank==r-1); end
  pos = zeros(1,nb);
  for r=1:nr do c = cols(r); pos(c) = 1:size(c,'*'); end
  for sweep=1:6
    if modulo(sweep,2)==1 then order = 2:nr; else order = nr-1:-1:1; end
    for r=order
      c = cols(r);
      key = pos(c);
      for j=1:size(c,'*')
        v = c(j); s = 0; m = 0;
        for e=F
          if modulo(sweep,2)==1 && edges(e,3)==v then
            s = s + pos(edges(e,1)) - ey(e)/(sz(edges(e,1),2)+1); m = m+1;
          elseif modulo(sweep,2)==0 && edges(e,1)==v then
            s = s + pos(edges(e,3)) - iy(e)/(sz(edges(e,3),2)+1); m = m+1;
          end
        end
        if m>0 then key(j) = s/m; end
      end
      [key,p] = sort(key,'g','i');
      c = c(p(:)'); cols(r) = c; pos(c) = 1:size(c,'*');
    end
  end

  // vertical positions: align the ports, keeping order and spacing
  vgap = 35;
  y = zeros(1,nb);
  for r=1:nr
    h = 0;
    for v=cols(r) do y(v) = h - sz(v,2); h = y(v) - vgap; end
  end
  for sweep=1:8
    if modulo(sweep,2)==1 then order = 1:nr; else order = nr:-1:1; end
    for r=order
      c = cols(r);
      if isempty(c) then continue; end
      want = y(c); weight = 0.01*ones(size(want));
      for j=1:size(c,'*')
        v = c(j); s = 0; m = 0;
        for e=F
          if edges(e,3)==v && (modulo(sweep,2)==1 || sweep>6) then
            s = s + y(edges(e,1)) + ey(e) - iy(e); m = m+1;
          elseif edges(e,1)==v && (modulo(sweep,2)==0 || sweep>6) then
            s = s + y(edges(e,3)) + iy(e) - ey(e); m = m+1;
          end
        end
        if m>0 then want(j) = s/m; weight(j) = m; end
      end
      y(c) = arrange_column(want, weight, sz(c,2)', vgap);
    end
  end

  // horizontal positions: wider space when many links go through
  x = zeros(1,nb); left = 0;
  for r=1:nr
    c = cols(r);
    if isempty(c) then continue; end
    w = max(sz(c,1));
    x(c) = left + (w - sz(c,1)')/2;
    m = 0;
    for e=D do if rank(edges(e,1))==r-1 then m = m+1; end; end
    left = left + w + 35 + 6*m;
  end

  // activation blocks: above the blocks they activate
  level = zeros(1,nb); level(find(data)) = 0;
  other = find(data==0);
  for it=1:nb
    for v=other
      t = [];
      for e=1:size(edges,'r')
        if edges(e,1)==v && edges(e,3)<>v && (data(edges(e,3))<>0 || level(edges(e,3))>0) then
          t = [t, level(edges(e,3))];
        end
      end
      if ~isempty(t) then level(v) = min(t)+1; end
    end
  end
  for v=other do if level(v)==0 then level(v) = 1; end; end
  top = max(y(find(data)) + sz(find(data),2)');
  for l=1:max([level,0])
    c = other(level(other)==l);
    if isempty(c) then continue; end
    want = zeros(size(c));
    for j=1:size(c,'*')
      s = [];
      for e=1:size(edges,'r')
        v = edges(e,3);
        if edges(e,1)==c(j) && v<>c(j) && (data(v)<>0 || level(v)<l) then s = [s, x(v)+sz(v,1)/2]; end
      end
      if isempty(s) then want(j) = 0; else want(j) = sum(s)/size(s,'*') - sz(c(j),1)/2; end
    end
    [want,p] = sort(want,'g','i'); c = c(p(:)'); want = want(:)';
    // same algorithm as for a column, from left to right
    u = arrange_column(-want - sz(c,1)', ones(size(want)), sz(c,1)', 30);
    x(c) = -u - sz(c,1)';
    y(c) = top + 50;
    top = max(y(c) + sz(c,2)');
  end

  // keep the diagram at the same place, then draw the links
  old = [%inf,%inf];
  for k=blocks
    o = scs_m.objs(k);
    old = min(old, o.graphics.orig(:)');
  end
  new = scs_m;
  for i=1:nb
    o = objs(i);
    o.graphics.orig = old + [x(i)-min(x), y(i)-min(y)];
    new.objs(blocks(i)) = o;
  end
  // free texts follow the closest block
  center = zeros(nb,2); moved = zeros(nb,2);
  for i=1:nb
    o = scs_m.objs(blocks(i)); p = new.objs(blocks(i));
    center(i,:) = o.graphics.orig(:)' + o.graphics.sz(:)'/2;
    moved(i,:) = p.graphics.orig(:)' - o.graphics.orig(:)';
  end
  for k=1:n
    o = scs_m.objs(k);
    if o.type<>'Text' then continue; end
    c = o.graphics.orig(:)' + o.graphics.sz(:)'/2;
    [m,i] = min((center(:,1)-c(1)).^2 + (center(:,2)-c(2)).^2);
    o.graphics.orig = o.graphics.orig(:)' + moved(i,:);
    new.objs(k) = o;
  end
  [new,failed] = scicos_reroute(new,recurse=%f);
  if failed>0 then msg = sprintf('%d signal(s) could not be drawn',failed); return; end
  scs_m = new; ok = %t;
endfunction

function box=arrange_box(o)
  orig = o.graphics.orig; s = o.graphics.sz;
  c = [orig(1)+s(1)/2; orig(2)+s(2)/2];
  p = rotate([orig(1), orig(1)+s(1); orig(2), orig(2)+s(2)],...
             o.graphics.theta*%pi/180, c);
  box = [min(p(1,:)), min(p(2,:)), max(p(1,:)), max(p(2,:))];
endfunction

function y=arrange_column(want,weight,h,gap)
// positions (bottom of the blocks, first one on top) as close as possible to
// want: y(i+1)+h(i+1)+gap <= y(i). Pool adjacent violators.
  off = zeros(size(h));
  for i=2:size(h,'*') do off(i) = off(i-1) + h(i) + gap; end
  t = want + off; // must be non increasing
  val = []; w = []; num = [];
  for i=1:size(t,'*')
    val = [val, t(i)]; w = [w, weight(i)]; num = [num, 1];
    while size(val,'*')>1 && val($)>val($-1)
      val($-1) = (val($-1)*w($-1) + val($)*w($))/(w($-1)+w($));
      w($-1) = w($-1) + w($); num($-1) = num($-1) + num($);
      val($) = []; w($) = []; num($) = [];
    end
  end
  y = [];
  for i=1:size(val,'*') do y = [y, val(i)*ones(1,num(i))]; end
  y = y - off;
endfunction
