function ok=scicos_shortcuts_save(keys)
// save the keyboard shortcuts in the user configuration file.
  fname=scicos_shortcuts_file();
  dir=file('dirname',fname);
  parent=file('dirname',dir);
  for d=[parent,dir]
    if ~file('exists',d) then
      if ~execstr('file(''mkdir'',d)',errcatch=%t) then lasterror();end
    end
  end
  ok=execstr('save(fname,keys)',errcatch=%t);
  if ~ok then lasterror();end
endfunction
