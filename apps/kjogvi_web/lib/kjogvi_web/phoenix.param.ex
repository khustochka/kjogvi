defimpl Phoenix.Param, for: Kjogvi.Geo.Location do
  def to_param(loc), do: loc.slug
end

defimpl Phoenix.Param, for: Kjogvi.Pages.Species do
  def to_param(species), do: Kjogvi.Pages.Species.to_slug(species)
end
