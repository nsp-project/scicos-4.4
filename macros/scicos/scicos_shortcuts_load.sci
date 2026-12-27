function keys=scicos_shortcuts_load(defaults)
// returns the keyboard shortcuts as a two columns matrix [key, command].
// They are read from the user configuration file, or from the file
// .scicos_short of the current directory (former location), and
// defaults is returned if none of these files can be read.
  keys=defaults;
  fname=scicos_shortcuts_file();
  if file('exists',fname) then
    if execstr('load(fname)',errcatch=%t) then return;end
    lasterror();
  end
  if file('exists','.scicos_short') then
    if execstr('load(''.scicos_short'')',errcatch=%t) then
      if exists('%scicos_short','local') then keys=%scicos_short;end
    else
      lasterror();
    end
  end
endfunction
