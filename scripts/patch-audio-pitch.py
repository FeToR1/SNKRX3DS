"""Restore CTR Source pitch, including pre-play values and cloned Sources."""
from pathlib import Path

base = Path(__file__).resolve().parent.parent / '.tools/lovepotion-src'
def edit(relative, old, new):
    path = base / relative
    text = path.read_text(encoding='utf-8')
    if new in text:
        return
    assert text.count(old) == 1, (relative, old)
    path.write_text(text.replace(old, new, 1), encoding='utf-8')

edit('platform/ctr/include/objects/source_ext.hpp',
     '        float GetVolume() const;',
     '''        float GetVolume() const;

        // SNKRX3DS: rate-based pitch for music slowdowns and varied SFX.
        void SetPitch(float pitch);
        float GetPitch() const;''')
edit('platform/ctr/include/objects/source_ext.hpp',
     '        AudioPool* pool;', '        AudioPool* pool;\n        float pitch = 1.0f;')
edit('platform/ctr/source/objects/source_ext.cpp',
     '    std::fill_n(this->buffers, 2, ndspWaveBuf {});',
     '    this->bufferCount = MAX_BUFFERS; // Static Source clones also initialize both slots.\n    std::fill_n(this->buffers, this->bufferCount, ndspWaveBuf {});')
edit('platform/ctr/source/objects/source_ext.cpp',
     '    this->samplesOffset = other.samplesOffset;',
     '    this->samplesOffset = other.samplesOffset;\n    this->pitch = other.pitch;')
edit('platform/ctr/source/objects/source_ext.cpp',
     '    ::DSP::Instance().ChannelReset(this->channel, this->channels, this->bitDepth, this->sampleRate);',
     '''    ::DSP::Instance().ChannelReset(this->channel, this->channels, this->bitDepth, this->sampleRate);
    ndspChnSetRate(this->channel, this->sampleRate * this->pitch);''')
edit('platform/ctr/source/objects/source_ext.cpp',
     'bool Source<Console::CTR>::IsPlaying() const',
     '''void Source<Console::CTR>::SetPitch(float pitch)
{
    auto lock = this->pool->Lock();
    this->pitch = pitch;
    if (this->valid)
        ndspChnSetRate(this->channel, this->sampleRate * pitch);
}

float Source<Console::CTR>::GetPitch() const
{
    auto lock = this->pool->Lock();
    return this->pitch;
}

bool Source<Console::CTR>::IsPlaying() const''')
edit('platform/ctr/source/objects/source_ext.cpp',
     '    if (this->pool->IsPlaying(this))\n        this->PauseAtomic();',
     '    if (this->valid) // Pool mutex is already held; avoid recursive locking.\n        this->PauseAtomic();')
edit('source/objects/source/wrap_source.cpp',
     '    // self->SetPitch(pitch);',
     '''#if defined(__3DS__)
    self->SetPitch(pitch);
#endif''')
edit('source/objects/source/wrap_source.cpp',
     '''int Wrap_Source::GetPitch(lua_State* L)
{
    return 0;
}''',
     '''int Wrap_Source::GetPitch(lua_State* L)
{
#if defined(__3DS__)
    auto* self = Wrap_Source::CheckSource(L, 1);
    lua_pushnumber(L, self->GetPitch());
    return 1;
#else
    return 0;
#endif
}''')
edit('source/objects/source/wrap_source.cpp',
     '    { "getVolume",          Wrap_Source::GetVolume          },',
     '''    { "getVolume",          Wrap_Source::GetVolume          },
#if defined(__3DS__)
    { "setPitch",           Wrap_Source::SetPitch           },
    { "getPitch",           Wrap_Source::GetPitch           },
#endif''')
print('Applied CTR pitch support for existing and cloned Sources.')
