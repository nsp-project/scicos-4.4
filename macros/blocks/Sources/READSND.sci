function [x,y,typ]=READSND(job,arg1,arg2)
// read a sound file (wav, au, flac, ogg ...) with libsndfile,
// one sample per channel at each activation.
  x=[];y=[];typ=[]
  select job
   case 'plot' then
    standard_draw(arg1)
   case 'getinputs' then
    [x,y,typ]=standard_inputs(arg1)
   case 'getoutputs' then
    [x,y,typ]=standard_outputs(arg1)
   case 'getorigin' then
    [x,y]=standard_origin(arg1)
   case 'set' then
    x=arg1;
    graphics=arg1.graphics;exprs=graphics.exprs
    model=arg1.model;
    while %t do
      [ok,fname,nchan,exprs]=getvalue(['Set sound file reader parameters';
				       'The activation period should be 1/(sample rate)'],..
				      ['Input file name';'Number of channels'],..
				      list('str',1,'vec',1),exprs)
      if ~ok then break,end
      fname=stripblanks(fname)
      if length(fname)==0 then
	message('A file name is required')
      elseif nchan<1 || nchan<>round(nchan) then
	message('Number of channels must be a positive integer')
      else
	[model,graphics,ok]=check_io(model,graphics,[],nchan,1,[])
	if ok then
	  model.ipar=[nchan;length(fname);str2code(fname)]
	  graphics.exprs=exprs;
	  x.graphics=graphics;x.model=model
	  break
	end
      end
    end
   case 'define' then
    fname='sound.wav'
    nchan=1
    model=scicos_model()
    model.sim=list('readsnd',4)
    model.out=nchan
    model.evtin=1
    model.ipar=[nchan;length(fname);str2code(fname)]
    model.blocktype='d'
    model.dep_ut=[%f %f]

    exprs=[fname;string(nchan)]
    gr_i=['txt=[''read'';''sound file''];';
	  'xstringb(orig(1),orig(2),txt,sz(1),sz(2),''fill'')']
    x=standard_define([4 2],model,exprs,gr_i,'READSND');
  end
endfunction
