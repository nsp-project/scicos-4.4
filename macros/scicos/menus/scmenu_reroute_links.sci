function scmenu_reroute_links()
// draws again all the links of the diagram
  Cmenu='';
  %pt=[];
  sc=scs_m;
  xinfo('Redraw links');
  [scs_m,%failed]=scicos_reroute(scs_m);
  scs_m=scicos_diagram_show(scs_m,win=curwin,margins=%t,scicos_uim=%t,scicos_istop=slevel<=1,read=%f);
  Select=[];
  edited=%t; scs_m_save=sc; nc_save=needcompile; enable_undo=%t;
  xinfo(' ');
  if %failed>0 then
    message(sprintf('%d signal(s) left unchanged: no path found (blocks too close).',%failed));
  end
endfunction
