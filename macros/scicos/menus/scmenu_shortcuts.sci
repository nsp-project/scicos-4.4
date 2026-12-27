function scmenu_shortcuts()
// edit the keyboard shortcuts in a dialog with one entry per command.
// This function is run with exec: variables are prefixed by % in order
// not to clash with the ones of scicos.
  Cmenu='';%pt=[];
  global %scicos_keys

  // the commands which can be given a shortcut, internal ones excepted
  %hidden=['CheckMove';'CheckSmartMove';'SelectLink';'CtrlSelect';
	   'SelectRegion';'Popup';'PlaceinDiagram';'PlaceDropped';
	   'BrowseTo';'Place in Browser';'Move';'Smart Move'];
  %names=m2s([]);%acts=m2s([]);
  for %i=1:size(%cor_item_exec,1)
    %n=%cor_item_exec(%i,1);%a=%cor_item_exec(%i,2);
    if %n<>%a && isempty(find(%n==%hidden)) && isempty(find(%a==%acts)) then
      %names=[%names;%n];%acts=[%acts;%a];
    end
  end

  // current key of each command. A command is given in %scicos_keys
  // by its label or by its action name.
  %vals=smat_create(size(%names,1),1,"");
  %first=[];%other=%scicos_keys([],:);
  for %i=1:size(%scicos_keys,1)
    %j=find(%cor_item_exec(:,1)==%scicos_keys(%i,2));
    if ~isempty(%j) then %j=find(%acts==%cor_item_exec(%j(1),2));end
    if isempty(%j) then
      %other=[%other;%scicos_keys(%i,:)];
    else
      if %vals(%j(1))=="" then %first=[%first;%j(1)];end
      %vals(%j(1))=%scicos_keys(%i,1);
    end
  end

  // commands with a shortcut are listed first
  for %i=1:size(%names,1)
    if isempty(find(%i==%first)) then %first=[%first;%i];end
  end
  %names=%names(%first);%acts=%acts(%first);%vals=%vals(%first);
  %labels=%names;
  %labels(%names=='CheckKeyMove')='Move';
  %labels(%names=='CheckKeySmartMove')='Smart Move';

  while %t
    %new=x_mdialog(['Keyboard shortcuts';
		    'One character per command, empty for no shortcut'],
		   %labels,%vals);
    if size(%new,'*')==0 then return;end // cancel
    %vals=stripblanks(%new);
    %err="";
    for %i=1:size(%vals,1)
      if %vals(%i)=="" then continue;end
      if length(%vals(%i))<>1 || ascii(%vals(%i))<33 || ascii(%vals(%i))>126 then
	%err=sprintf('%s: ""%s"" is not a single character',%labels(%i),%vals(%i));
	break;
      end
      %j=find(%vals==%vals(%i));
      if size(%j,'*')>1 then
	%err=sprintf('""%s"" is used for %s and %s',%vals(%i),
		     %labels(%j(1)),%labels(%j(2)));
	break;
      end
    end
    if %err=="" then break;end
    message(%err);
  end

  %scicos_keys=%other;
  for %i=1:size(%vals,1)
    if %vals(%i)<>"" then %scicos_keys=[%scicos_keys;%vals(%i),%names(%i)];end
  end
  if ~scicos_shortcuts_save(%scicos_keys) then
    message(['Cannot save the shortcuts in';scicos_shortcuts_file()]);
  end
endfunction
