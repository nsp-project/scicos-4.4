function scmenu_arrange_blocks()
// moves the blocks and draws again the links
  Cmenu='';
  %pt=[];
  sc=scs_m;
  xinfo('Arrange blocks');
  [scs_m,%ok,%msg]=scicos_arrange(scs_m);
  if %ok then
    scs_m=scicos_diagram_show(scs_m,win=curwin,margins=%t,scicos_uim=%t,scicos_istop=slevel<=1,read=%f);
    Select=[];
    edited=%t; scs_m_save=sc; nc_save=needcompile; enable_undo=%t;
  else
    message(['Diagram left unchanged:'; %msg]);
  end
  xinfo(' ');
endfunction
