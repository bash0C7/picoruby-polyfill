module ObjectSpace
  def _dump(obj, output)
    raise NotImplementedError, "ObjectSpace.dump is not implemented on PicoRuby"
  end

  def _dump_all(output, full, since, shapes)
    raise NotImplementedError, "ObjectSpace.dump_all is not implemented on PicoRuby"
  end

  def _dump_shapes(output, since)
    raise NotImplementedError, "ObjectSpace.dump_shapes is not implemented on PicoRuby"
  end

  module_function :_dump, :_dump_all, :_dump_shapes
end
