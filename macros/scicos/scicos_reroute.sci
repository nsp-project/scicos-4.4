function [scs_m,failed]=scicos_reroute(scs_m,recurse=%t)
// Draws again the links of a diagram: horizontal and vertical segments which
// avoid the blocks. The blocks are not moved but the split points are: each
// signal is a tree, and the splits are put at its branch points. Connections
// between blocks are not changed. Super blocks are processed too.
// Implicit links are left unchanged. With recurse=%f super blocks are not
// entered.
//
// failed: number of signals left unchanged because no path was found.
//
// Copyright (C) 2027 Jean-Philippe Chancelier (Enpc)
// GPL v2 or later

  failed = 0;
  splits = ['SPLIT_f','CLKSPLIT_f','BUSSPLIT','IMPSPLIT_f'];
  n = length(scs_m.objs);
  boxes = zeros(0,4); // obstacles [xmin,ymin,xmax,ymax]
  links = [];
  for k=1:n
    o = scs_m.objs(k);
    if o.type=='Link' then
      links = [links,k];
    elseif o.type=='Block' then
      if recurse && o.model.sim(1)=='super' && o.gui<>'PAL_f' then
        [sub,f] = scicos_reroute(o.model.rpar);
        o.model.rpar = sub; scs_m.objs(k) = o;
        failed = failed + f;
      end
      if ~or(o.gui==splits) then boxes = [boxes; reroute_box(o)]; end
    end
  end
  if isempty(links) then return; end

  // the nets: one output port and everything connected to it
  nets = list();
  for k=links
    lk = scs_m.objs(k);
    o = scs_m.objs(lk.from(1));
    if or(o.gui==splits) || lk.ct(2)==2 || lk.from(3)<>0 then continue; end
    net = hash(root=k, ct=lk.ct(2), splits=[], sinks=[], inner=[]);
    [net,ok] = reroute_collect(scs_m,net,k,splits);
    if ok then
      net.src = reroute_port(scs_m.objs(lk.from(1)),lk.from(2),lk.ct(2),0);
      net.dst = zeros(0,7);
      for s=net.sinks
        l = scs_m.objs(s);
        net.dst = [net.dst; reroute_port(scs_m.objs(l.to(1)),l.to(2),lk.ct(2),1)];
      end
      // event links after the others, short nets first
      q = [net.src(1:2); net.dst(:,1:2)];
      net.order = sum(max(q,'r')-min(q,'r')) + 1.e6*(lk.ct(2)==-1);
      nets($+1) = net;
    end
  end
  if length(nets)==0 then return; end

  // stubs: the link leaves a port straight for a few units
  margin = 5; stub = 6;
  order = [];
  for i=1:length(nets)
    net = nets(i);
    net.src = reroute_stub(net.src,boxes,margin,stub);
    for j=1:size(net.dst,'r')
      q = reroute_stub(net.dst(j,:),boxes,margin,stub);
      if j==1 then dst = q; else dst = [dst;q]; end
    end
    net.dst = dst;
    nets(i) = net;
    order = [order, net.order];
  end
  [order,perm] = sort(order,'g','i');

  // the grid
  xs = []; ys = []; xm = []; ym = [];
  for i=1:length(nets)
    q = [nets(i).src; nets(i).dst];
    xm = [xm; q(:,4)]; ym = [ym; q(:,5)];
  end
  if ~isempty(boxes) then
    xs = [boxes(:,1)-margin; boxes(:,3)+margin; boxes(:,1)-margin-8; boxes(:,3)+margin+8];
    ys = [boxes(:,2)-margin; boxes(:,4)+margin; boxes(:,2)-margin-8; boxes(:,4)+margin+8];
  end
  ax = [xm; xs]; ay = [ym; ys];
  xs = [xs; min(ax)-20; max(ax)+20; min(ax)-32; max(ax)+32];
  ys = [ys; min(ay)-20; max(ay)+20; min(ay)-32; max(ay)+32];
  xs = reroute_coords(xm,xs);
  ys = reroute_coords(ym,ys);
  nx = size(xs,'*'); ny = size(ys,'*'); N = nx*ny;

  // length of the edge leaving each node in the directions E,N,W,S (-1: none)
  H = (xs(2:$)-xs(1:$-1))*ones(1,ny);
  V = ones(nx,1)*(ys(2:$)-ys(1:$-1))';
  for b=1:size(boxes,'r')
    xl = boxes(b,1)-margin+0.01; xh = boxes(b,3)+margin-0.01;
    yl = boxes(b,2)-margin+0.01; yh = boxes(b,4)+margin-0.01;
    I = find(xs(1:$-1)<xh & xs(2:$)>xl); J = find(ys>yl & ys<yh);
    if ~isempty(I) && ~isempty(J) then H(I,J) = -1; end
    I = find(xs>xl & xs<xh); J = find(ys(1:$-1)<yh & ys(2:$)>yl);
    if ~isempty(I) && ~isempty(J) then V(I,J) = -1; end
  end
  E = -ones(nx,ny); E(1:$-1,:) = H;
  W = -ones(nx,ny); W(2:$,:) = H;
  No = -ones(nx,ny); No(:,1:$-1) = V;
  So = -ones(nx,ny); So(:,2:$) = V;
  len = [matrix(E,1,N); matrix(No,1,N); matrix(W,1,N); matrix(So,1,N)];

  // penalty for entering a node in a direction: other links, other ports
  pen = zeros(4,N);
  for i=1:length(nets)
    q = [nets(i).src; nets(i).dst];
    for j=1:size(q,'r')
      nd = reroute_node(xs,ys,q(j,4),q(j,5));
      pen(:,nd) = pen(:,nd) + 40;
    end
  end

  for ii=perm(:)'
    net = nets(ii);
    q = [net.src; net.dst];
    own = [];
    for j=1:size(q,'r')
      nd = reroute_node(xs,ys,q(j,4),q(j,5));
      own = [own, nd];
      pen(:,nd) = pen(:,nd) - 40;
    end
    [tree,ok] = reroute_net(xs,ys,len,pen,net);
    if ok then
      scs_m = reroute_apply(scs_m,net,xs,ys,tree);
      pen = reroute_penalize(pen,len,tree,nx);
    else
      failed = failed + 1;
      for nd=own do pen(:,nd) = pen(:,nd) + 40; end
    end
  end
endfunction

function box=reroute_box(o)
  orig = o.graphics.orig; sz = o.graphics.sz;
  c = [orig(1)+sz(1)/2; orig(2)+sz(2)/2];
  p = rotate([orig(1), orig(1)+sz(1); orig(2), orig(2)+sz(2)],...
             o.graphics.theta*%pi/180, c);
  box = [min(p(1,:)), min(p(2,:)), max(p(1,:)), max(p(2,:))];
endfunction

function p=reroute_port(o,num,typ,into)
// [x,y,outward direction 1:E 2:N 3:W 4:S, box of the block] for a port
  if into==1 then
    [x,y,t] = getinputs(o);
  else
    [x,y,t] = getoutputs(o);
  end
  // implicit ports are numbered with the regular ones
  if typ==-1 then I = find(t==-1); else I = find(t<>-1); end
  x = x(I(num)); y = y(I(num));
  orig = o.graphics.orig; sz = o.graphics.sz;
  c = [orig(1)+sz(1)/2; orig(2)+sz(2)/2];
  q = rotate([x;y], o.graphics.theta*%pi/180, c);
  p = [q(1), q(2)];
  box = reroute_box(o);
  // the closest side (some ports are inside the box: round blocks)
  [m,d] = max([p(1)-box(3), p(2)-box(4), box(1)-p(1), box(2)-p(2)]);
  p = [p, d, box];
endfunction

function q=reroute_stub(p,boxes,margin,stub)
// p=[x,y,dir,box of the block]; returns [x,y,dir,xstub,ystub]
  dx = [1,0,-1,0]; dy = [0,1,0,-1];
  // long enough to leave the margin of its own block
  out = [p(6)-p(1), p(7)-p(2), p(1)-p(4), p(2)-p(5)];
  s = max(stub, out(p(3))+margin+1);
  xs = p(1) + s*dx(p(3)); ys = p(2) + s*dy(p(3));
  if ~isempty(boxes) then
    if or(xs > boxes(:,1)-margin & xs < boxes(:,3)+margin & ...
          ys > boxes(:,2)-margin & ys < boxes(:,4)+margin) then
      xs = p(1); ys = p(2);
    end
  end
  q = [p(1:3), xs, ys];
endfunction

function [net,ok]=reroute_collect(scs_m,net,k,splits)
// follows link k through the splits
  ok = %t;
  lk = scs_m.objs(k);
  o = scs_m.objs(lk.to(1));
  if ~or(o.gui==splits) then
    net.sinks = [net.sinks, k];
    ok = lk.to(3)==1;
    return;
  end
  net.splits = [net.splits, lk.to(1)];
  if lk.ct(2)==-1 then out = o.graphics.peout; else out = o.graphics.pout; end
  out = out(out<>0);
  if size(out,'*')<>2 then ok = %f; return; end
  for l=out(:)'
    if l<>k then
      m = scs_m.objs(l);
      [net,ok] = reroute_collect(scs_m,net,l,splits);
      if ~ok then return; end
      if or(scs_m.objs(m.to(1)).gui==splits) then net.inner = [net.inner, l]; end
    end
  end
endfunction

function v=reroute_coords(must,extra)
// sorted grid coordinates: all of must, and the extra ones not too close
  v = unique(must(:));
  for x=extra(:)'
    if min(abs(v-x))>4 then v = [v; x]; end
  end
  v = sort(v,'g','i');
  v = v(:);
endfunction

function nd=reroute_node(xs,ys,x,y)
  [m,i] = min(abs(xs-x));
  [m,j] = min(abs(ys-y));
  nd = i + (j-1)*size(xs,'*');
endfunction

function [tree,ok]=reroute_net(xs,ys,len,pen,net)
// tree(d,node) is true if the tree has an edge from node in direction d
  nx = size(xs,'*'); N = size(len,'c');
  step = [1,nx,-1,-nx]; rev = [3,4,1,2];
  turn = 25;
  tree = zeros(4,N);
  root = reroute_node(xs,ys,net.src(4),net.src(5));
  intree = zeros(1,N); intree(root) = 1;
  ok = %t;
  // sinks, the closest first
  dist = abs(net.dst(:,1)-net.src(1)) + abs(net.dst(:,2)-net.src(2));
  [dist,perm] = sort(dist,'g','i');
  leaf = [];
  for s=perm(:)'
    goal = reroute_node(xs,ys,net.dst(s,4),net.dst(s,5));
    indir = rev(net.dst(s,3));
    gx = xs(modulo(goal-1,nx)+1); gy = ys(floor((goal-1)/nx)+1);
    best = %inf*ones(4,N); par = zeros(4,N);
    hk = []; hs = []; hg = []; nh = 0;
    // starting moves from the tree
    for nd=find(intree)
      deg = sum(tree(:,nd));
      if nd<>root && (deg>=3 || or(nd==leaf)) then continue; end
      if nd==root && deg>=1 then
        if deg>=2 then continue; end
      end
      for d=1:4
        if tree(d,nd)<>0 || len(d,nd)<0 then continue; end
        extra = 0;
        if nd==root && deg==0 then
          if d==rev(net.src(3)) && (net.src(1)<>net.src(4) || net.src(2)<>net.src(5)) then continue; end
          if d<>net.src(3) then extra = turn; end
        end
        m = nd + step(d);
        if intree(m) then continue; end
        g = len(d,nd) + pen(d,m) + extra;
        if m==goal then
          if d==rev(indir) then continue; end
          if d<>indir then g = g + turn; end
        end
        if g<best(d,m) then
          best(d,m) = g; par(d,m) = -nd;
          x = xs(modulo(m-1,nx)+1); y = ys(floor((m-1)/nx)+1);
          // push
          nh = nh+1; i = nh; key = g+abs(x-gx)+abs(y-gy);
          while i>1
            j = floor(i/2);
            if hk(j)<=key then break; end
            hk(i) = hk(j); hs(i) = hs(j); hg(i) = hg(j); i = j;
          end
          hk(i) = key; hs(i) = d+4*(m-1); hg(i) = g;
        end
      end
    end
    found = 0;
    while nh>0
      st = hs(1); g = hg(1);
      // pop
      key = hk(nh); v = hs(nh); w = hg(nh); nh = nh-1; i = 1;
      while 2*i<=nh
        j = 2*i;
        if j<nh then if hk(j+1)<hk(j) then j = j+1; end; end
        if key<=hk(j) then break; end
        hk(i) = hk(j); hs(i) = hs(j); hg(i) = hg(j); i = j;
      end
      if nh>0 then hk(i) = key; hs(i) = v; hg(i) = w; end
      nd = floor((st-1)/4)+1; d0 = st - 4*(nd-1);
      if g>best(d0,nd) then continue; end
      if nd==goal then found = st; break; end
      for d=1:4
        l = len(d,nd);
        if l<0 || d==rev(d0) then continue; end
        m = nd + step(d);
        if intree(m) then continue; end
        gm = g + l + pen(d,m);
        if d<>d0 then gm = gm + turn; end
        if m==goal then
          if d==rev(indir) then continue; end
          if d<>indir then gm = gm + turn; end
        end
        if gm<best(d,m) then
          best(d,m) = gm; par(d,m) = st;
          x = xs(modulo(m-1,nx)+1); y = ys(floor((m-1)/nx)+1);
          nh = nh+1; i = nh; key = gm+abs(x-gx)+abs(y-gy);
          while i>1
            j = floor(i/2);
            if hk(j)<=key then break; end
            hk(i) = hk(j); hs(i) = hs(j); hg(i) = hg(j); i = j;
          end
          hk(i) = key; hs(i) = d+4*(m-1); hg(i) = gm;
        end
      end
    end
    if found==0 then ok = %f; return; end
    // add the path to the tree
    st = found;
    while %t
      nd = floor((st-1)/4)+1; d = st - 4*(nd-1);
      p = par(d,nd);
      prev = nd - step(d);
      tree(d,prev) = 1; tree(rev(d),nd) = 1;
      intree(nd) = 1;
      if p<0 then break; end
      st = p;
    end
    leaf = [leaf, goal];
  end
endfunction

function scs_m=reroute_apply(scs_m,net,xs,ys,tree)
// walks the tree from the source and rewrites the links and the splits
  nx = size(xs,'*');
  step = [1,nx,-1,-nx]; rev = [3,4,1,2];
  root = reroute_node(xs,ys,net.src(4),net.src(5));
  goals = [];
  for s=1:size(net.dst,'r')
    goals = [goals, reroute_node(xs,ys,net.dst(s,4),net.dst(s,5))];
  end
  base = scs_m.objs(net.root);
  inner = net.inner; nsp_used = 0;
  // stack of branches to follow: node, incoming direction, origin, points
  stack = list(list(root, 0, base.from, [net.src(1:2)], net.root));
  while length(stack)>0
    item = stack($); stack($) = null();
    nd = item(1); from = item(3); pts = item(4); num = item(5); came = item(2);
    while %t
      x = xs(modulo(nd-1,nx)+1); y = ys(floor((nd-1)/nx)+1);
      pts = [pts; x,y];
      ch = find(tree(:,nd)');
      if came<>0 then ch = ch(ch<>came); end
      if size(ch,'*')<>1 then break; end
      came = rev(ch); nd = nd + step(ch);
    end
    if isempty(ch) then
      s = find(goals==nd);
      k = net.sinks(s);
      if num==0 then num = k; else
        // root link going straight to a sink: only when there is one sink
        num = num;
      end
      old = scs_m.objs(k);
      to = old.to;
      pts = [pts; net.dst(s,1:2)];
      lab = old;
    else
      // a split at this node
      nsp_used = nsp_used+1;
      ks = net.splits(nsp_used);
      to = [ks,1,1];
      lab = base;
    end
    if num==0 then num = inner($); inner($) = []; end
    lk = lab;
    p = reroute_simplify(pts);
    lk.xx = p(:,1); lk.yy = p(:,2);
    lk.from = from; lk.to = to;
    scs_m.objs(num) = lk;
    // connect both ends
    scs_m = reroute_connect(scs_m,from,num,net.ct);
    scs_m = reroute_connect(scs_m,to,num,net.ct);
    if ~isempty(ch) then
      o = scs_m.objs(ks);
      o.graphics.orig = [x,y];
      if net.ct==-1 then
        o.graphics.pein = num;
      else
        o.graphics.pin = num;
      end
      scs_m.objs(ks) = o;
      for i=1:size(ch,'*')
        m = nd + step(ch(i));
        // find where this branch ends to choose its link number
        e = m; c = rev(ch(i));
        while %t
          cc = find(tree(:,e)'); cc = cc(cc<>c);
          if size(cc,'*')<>1 then break; end
          c = rev(cc); e = e + step(cc);
        end
        next = 0;
        if isempty(cc) then next = net.sinks(find(goals==e)); end
        stack($+1) = list(m, rev(ch(i)), [ks,i,0], [x,y], next);
      end
    end
  end
endfunction

function scs_m=reroute_connect(scs_m,end_,num,ct)
// end_=[block,port,into]: records link num on the port
  o = scs_m.objs(end_(1));
  if ct==-1 then
    if end_(3)==1 then o.graphics.pein(end_(2)) = num;
    else o.graphics.peout(end_(2)) = num; end
  else
    if end_(3)==1 then o.graphics.pin(end_(2)) = num;
    else o.graphics.pout(end_(2)) = num; end
  end
  scs_m.objs(end_(1)) = o;
endfunction

function p=reroute_simplify(pts)
// removes repeated and aligned points
  p = pts(1,:);
  for i=2:size(pts,'r')
    q = pts(i,:);
    if max(abs(q-p($,:)))<1.e-6 then continue; end
    if size(p,'r')>=2 then
      a = p($-1,:); b = p($,:);
      if (abs(a(1)-b(1))<1.e-6 && abs(b(1)-q(1))<1.e-6) || ...
         (abs(a(2)-b(2))<1.e-6 && abs(b(2)-q(2))<1.e-6) then
        p($,:) = q; continue;
      end
    end
    p = [p; q];
  end
endfunction

function pen=reroute_penalize(pen,len,tree,nx)
// makes the next links avoid this one: no overlap, few crossings
  step = [1,nx,-1,-nx]; rev = [3,4,1,2];
  for nd=find(sum(tree,'r')>0)
    h = tree(1,nd)+tree(3,nd) > 0; v = tree(2,nd)+tree(4,nd) > 0;
    for d=find(tree(:,nd)')
      m = nd + step(d);
      pen(d,m) = pen(d,m) + 6*len(d,nd);
    end
    if h then pen(2,nd) = pen(2,nd)+15; pen(4,nd) = pen(4,nd)+15; end
    if v then pen(1,nd) = pen(1,nd)+15; pen(3,nd) = pen(3,nd)+15; end
  end
endfunction
