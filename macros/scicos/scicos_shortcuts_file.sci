function fname=scicos_shortcuts_file()
// file where the user keyboard shortcuts of scicos are saved:
// nsp/scicos_shortcuts in the user configuration directory.
  dir=getenv('XDG_CONFIG_HOME','');
  if dir=="" then
    if %win32 then
      dir=getenv('APPDATA','');
    else
      dir=file('join',[getenv('HOME','');'.config']);
    end
  end
  fname=file('join',[dir;'nsp';'scicos_shortcuts']);
endfunction
