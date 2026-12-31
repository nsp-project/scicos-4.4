function [x,y,typ]=WRITESND(job,arg1,arg2)
// write a sound file (wav, au, flac or ogg) with libsndfile,
// one sample per channel at each activation.
  x=[];y=[];typ=[]
  select job
   case 'plot' then
    standard_draw(arg1)
   case 'getinputs' then
    [x,y,typ]=standard_inputs(arg1)
   case 'getoutputs' then
    x=[];y=[];typ=[];
   case 'getorigin' then
    [x,y]=standard_origin(arg1)
   case 'set' then
    x=arg1;
    graphics=arg1.graphics;exprs=graphics.exprs
    model=arg1.model;
    while %t do
      [ok,fname,rate,nchan,exprs]=getvalue(['Set sound file writer parameters';
					    'The activation period should be 1/(sample rate)'],..
					   ['Output file name (.wav .au .flac .ogg)';
					    'Sample rate (Hz)';
					    'Number of channels'],..
					   list('str',1,'vec',1,'vec',1),exprs)
      if ~ok then break,end
      fname=stripblanks(fname)
      if length(fname)==0 then
	message('A file name is required')
      elseif rate<1 || rate<>round(rate) then
	message('Sample rate must be a positive integer')
      elseif nchan<1 || nchan<>round(nchan) then
	message('Number of channels must be a positive integer')
      else
	[model,graphics,ok]=check_io(model,graphics,nchan,[],1,[])
	if ok then
	  model.ipar=[nchan;rate;length(fname);str2code(fname)]
	  graphics.exprs=exprs;
	  x.graphics=graphics;x.model=model
	  break
	end
      end
    end
   case 'define' then
    fname='sound.wav'
    rate=22050
    nchan=1
    model=scicos_model()
    model.sim=list('writesnd',4)
    model.in=nchan
    model.evtin=1
    model.ipar=[nchan;rate;length(fname);str2code(fname)]
    model.blocktype='d'
    model.dep_ut=[%t %f]

    exprs=[fname;string(rate);string(nchan)]
    gr_i=['txt=[''write'';''sound file''];';
	  'xstringb(orig(1),orig(2),txt,sz(1),sz(2),''fill'')']
    x=standard_define([4 2],model,exprs,gr_i,'WRITESND');
  end
endfunction
