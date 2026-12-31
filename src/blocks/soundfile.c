/* Nsp
 * Copyright (C) 2026 Jean-Philippe Chancelier Enpc/Cermics
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * Scicos blocks which read and write sound files with libsndfile.
 * One frame (one sample per channel) is processed at each activation.
 *--------------------------------------------------------------------------*/

#include "blocks.h"
#include <nsp/system.h>

void readsnd (scicos_block * block, int flag);
void writesnd (scicos_block * block, int flag);

#ifdef WITH_SNDFILE

#include <sndfile.h>

typedef struct _snd_data snd_data;

struct _snd_data
{
  SNDFILE *sf;
  double *frame;		/* one sample for each channel */
};

/* file name given by len ascii codes, NSP/ and HOME/ are expanded */

static void snd_get_name (const int *codes, int len, char *name)
{
  char str[FSIZE];
  int i;
  len = Min (len, FSIZE - 1);
  for (i = 0; i < len; i++)
    str[i] = codes[i];
  str[len] = '\0';
  nsp_path_expand (str, name, FSIZE);
}

/* file format deduced from the file name, 0 if unknown */

static int snd_format (const char *name)
{
  const char *ext = strrchr (name, '.');
  if (ext == NULL)
    return 0;
  if (g_ascii_strcasecmp (ext, ".wav") == 0)
    return SF_FORMAT_WAV | SF_FORMAT_PCM_16;
  if (g_ascii_strcasecmp (ext, ".au") == 0 || g_ascii_strcasecmp (ext, ".snd") == 0)
    return SF_FORMAT_AU | SF_FORMAT_PCM_16;
  if (g_ascii_strcasecmp (ext, ".flac") == 0)
    return SF_FORMAT_FLAC | SF_FORMAT_PCM_16;
  if (g_ascii_strcasecmp (ext, ".ogg") == 0)
    return SF_FORMAT_OGG | SF_FORMAT_VORBIS;
  return 0;
}

static void snd_free (scicos_block * block)
{
  snd_data *D = (snd_data *) (*block->work);
  if (D == NULL)
    return;
  if (D->sf != NULL)
    sf_close (D->sf);
  scicos_free (D->frame);
  scicos_free (D);
  *block->work = NULL;
}

static snd_data *snd_alloc (scicos_block * block, int nchan)
{
  int i;
  snd_data *D = scicos_malloc (sizeof (snd_data));
  if (D == NULL)
    return NULL;
  D->sf = NULL;
  if ((D->frame = scicos_malloc (nchan * sizeof (double))) == NULL)
    {
      scicos_free (D);
      return NULL;
    }
  for (i = 0; i < nchan; i++)
    D->frame[i] = 0.0;
  *block->work = D;
  return D;
}

/* read the next frame, zeros are returned after the end of file */

static void snd_next_frame (snd_data * D, int nchan)
{
  int i;
  if (sf_readf_double (D->sf, D->frame, 1) != 1)
    for (i = 0; i < nchan; i++)
      D->frame[i] = 0.0;
}

/* ipar = [ number of channels, length of name, name codes ] */

void readsnd (scicos_block * block, int flag)
{
  int *ipar = GetIparPtrs (block);
  int nchan = ipar[0];
  snd_data *D = (snd_data *) (*block->work);

  if (flag == 4)
    {
      char name[FSIZE];
      SF_INFO info = { 0 };
      snd_get_name (ipar + 2, ipar[1], name);
      if ((D = snd_alloc (block, nchan)) == NULL)
	{
	  set_block_error (-16);
	  return;
	}
      if ((D->sf = sf_open (name, SFM_READ, &info)) == NULL)
	{
	  Coserror ("Error: cannot open sound file %s: %s\n", name, sf_strerror (NULL));
	  snd_free (block);
	  return;
	}
      if (info.channels != nchan)
	{
	  Coserror ("Error: %s has %d channel(s), the block expects %d\n",
		    name, info.channels, nchan);
	  snd_free (block);
	  return;
	}
      snd_next_frame (D, nchan);
    }
  else if (D == NULL)
    {
      return;
    }
  else if (flag == 1)
    {
      double *y = GetRealOutPortPtrs (block, 1);
      int i;
      for (i = 0; i < nchan; i++)
	y[i] = D->frame[i];
    }
  else if (flag == 2 && GetNevIn (block) > 0)
    {
      snd_next_frame (D, nchan);
    }
  else if (flag == 5)
    {
      snd_free (block);
    }
}

/* ipar = [ number of channels, sample rate, length of name, name codes ] */

void writesnd (scicos_block * block, int flag)
{
  int *ipar = GetIparPtrs (block);
  int nchan = ipar[0];
  snd_data *D = (snd_data *) (*block->work);

  if (flag == 4)
    {
      char name[FSIZE];
      SF_INFO info = { 0 };
      snd_get_name (ipar + 3, ipar[2], name);
      info.channels = nchan;
      info.samplerate = ipar[1];
      if ((info.format = snd_format (name)) == 0)
	{
	  Coserror ("Error: %s: extension should be .wav, .au, .flac or .ogg\n", name);
	  return;
	}
      if ((D = snd_alloc (block, nchan)) == NULL)
	{
	  set_block_error (-16);
	  return;
	}
      if ((D->sf = sf_open (name, SFM_WRITE, &info)) == NULL)
	{
	  Coserror ("Error: cannot create sound file %s: %s\n", name, sf_strerror (NULL));
	  snd_free (block);
	  return;
	}
      /* values outside [-1,1] are clipped instead of wrapping around */
      sf_command (D->sf, SFC_SET_CLIPPING, NULL, SF_TRUE);
    }
  else if (D == NULL)
    {
      return;
    }
  else if (flag == 2 && GetNevIn (block) > 0)
    {
      double *u = GetRealInPortPtrs (block, 1);
      int i;
      for (i = 0; i < nchan; i++)
	D->frame[i] = u[i];
      if (sf_writef_double (D->sf, D->frame, 1) != 1)
	Coserror ("Error: write error in sound file: %s\n", sf_strerror (D->sf));
    }
  else if (flag == 5)
    {
      snd_free (block);
    }
}

#else

void readsnd (scicos_block * block, int flag)
{
  if (flag == 4)
    Coserror ("Error: nsp was compiled without libsndfile\n");
}

void writesnd (scicos_block * block, int flag)
{
  if (flag == 4)
    Coserror ("Error: nsp was compiled without libsndfile\n");
}

#endif
