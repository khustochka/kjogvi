defmodule KjogviWeb.FormComponents do
  @moduledoc """
  Components for building forms.
  """

  use Phoenix.Component

  alias KjogviWeb.IconComponents
  alias KjogviWeb.BaseComponents
  alias Phoenix.LiveView.JS
  use Gettext, backend: KjogviWeb.Gettext

  import IconComponents

  @doc """
  Only implemented for password so far
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any

  attr :type, :string,
    default: "text",
    values: ~w(checkbox color date datetime-local email file month number password
               search select tel text textarea time url week)

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :errors, :list, default: []
  attr :checked, :boolean, doc: "the checked flag for checkbox inputs"
  attr :prompt, :string, default: nil, doc: "the prompt for select inputs"
  attr :options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2"
  attr :multiple, :boolean, default: false, doc: "the multiple flag for select inputs"
  attr :class, :string, default: nil, doc: "the input class to use over defaults"
  attr :error_class, :string, default: nil, doc: "the input error class to use over defaults"
  attr :password_toggle, :boolean, default: true, doc: "whether to toggle password visibility"

  attr :rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign(:errors, Enum.map(errors, &BaseComponents.translate_error(&1)))
    |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(%{type: "password"} = assigns) do
    ~H"""
    <fieldset class="fieldset mb-2">
      <label for={@id}>
        <span :if={@label} class="block text-sm font-medium font-header leading-6 text-zinc-800">{@label}</span>
        <div class="relative">
          <input
            type={@type}
            name={@name}
            id={@id}
            value={Phoenix.HTML.Form.normalize_value(@type, @value)}
            class={[
              "block w-full rounded-lg text-zinc-900 focus:ring-0 sm:text-sm sm:leading-6",
              @password_toggle && "pe-10",
              @errors == [] && "border-zinc-300 focus:border-zinc-400",
              @errors != [] && "border-rose-400 focus:border-rose-400",
              @class
            ]}
            {@rest}
          />
          <.password_visibility_toggle :if={@password_toggle} for={@id} />
        </div>
      </label>
      <BaseComponents.error :for={msg <- @errors}>{msg}</BaseComponents.error>
    </fieldset>
    """
  end

  @doc """
  An eye icon that toggles the visibility of a password input.

  Pass the target input's id via `for`. Clicking the toggle does not move focus
  off the input.
  """
  attr :for, :string, required: true, doc: "the id of the password input to toggle"

  def password_visibility_toggle(assigns) do
    ~H"""
    <span
      onmousedown="event.preventDefault()"
      phx-click={
        JS.toggle_attribute({:type, :password, :text}, to: "input##{@for}")
        |> JS.toggle(to: {:inner, ".js-show-label"})
        |> JS.toggle(to: {:inner, ".js-hide-label"})
      }
      class="hover:cursor-pointer text-zinc-400 absolute pe-3 end-0 inset-y-2 pt-[3px]"
    >
      <span class="js-show-label" title="Show password">
        <.icon name="hero-eye" class="w-5 h-5 block" />
        <span class="sr-only">Show password</span>
      </span>
      <span class="js-hide-label hidden" title="Hide password">
        <.icon name="hero-eye-slash" class="w-5 h-5 block" />
        <span class="sr-only">Hide password</span>
      </span>
    </span>
    """
  end

  @doc """
  Renders a button with navigation support.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" variant="primary">Send!</.button>
      <.button navigate={~p"/"}>Home</.button>
  """
  attr :rest, :global, include: ~w(href navigate patch method download name value disabled type)
  attr :class, :any

  attr :variant, :string,
    values: ~w(primary danger),
    default: "primary",
    doc: "`danger` renders red, for destructive actions"

  slot :inner_block, required: true

  @variant_classes %{
    "primary" => "bg-zinc-900 hover:bg-zinc-700 disabled:bg-zinc-500",
    "danger" => "bg-rose-700 hover:bg-rose-600 disabled:bg-rose-400"
  }

  @spec button(%{:rest => nil | maybe_improper_list() | map(), optional(any()) => any()}) ::
          Phoenix.LiveView.Rendered.t()
  def button(%{rest: rest} = assigns) do
    assigns =
      assign(assigns, :class, [
        "phx-submit-loading:opacity-75 rounded-lg py-2 px-3",
        Map.fetch!(@variant_classes, assigns.variant),
        "text-sm font-medium font-header leading-6 text-white active:text-white/80",
        assigns[:class]
      ])

    if rest[:href] || rest[:navigate] || rest[:patch] do
      ~H"""
      <.link class={@class} {@rest}>
        {render_slot(@inner_block)}
      </.link>
      """
    else
      ~H"""
      <button class={@class} {@rest}>
        {render_slot(@inner_block)}
      </button>
      """
    end
  end

  @doc """
  Icon button copying the text of the element with the `target` ID to the clipboard.

  Where the clipboard is unavailable (browsers allow it only over HTTPS and on
  localhost), it selects the text instead, ready to be copied by hand.

  ## Examples

      <code id="token">{@token}</code>
      <.copy_button id="copy-token" target="token" label="Copy token" />
  """
  attr :id, :string, required: true
  attr :target, :string, required: true, doc: "ID of the element whose text is copied"
  attr :label, :string, default: "Copy", doc: "tooltip and screen reader text"

  def copy_button(assigns) do
    ~H"""
    <button
      id={@id}
      type="button"
      phx-hook=".CopyText"
      data-target={@target}
      title={@label}
      class="shrink-0 rounded p-1 text-slate-500 hover:bg-slate-200 hover:text-slate-900"
    >
      <span data-copy-icon><.icon name="hero-clipboard-document" class="block h-5 w-5" /></span>
      <span data-copied-icon class="hidden">
        <.icon name="hero-check" class="block h-5 w-5 text-emerald-700" />
      </span>
      <span data-label class="sr-only" aria-live="polite" phx-no-format>{@label}</span>
      <script :type={Phoenix.LiveView.ColocatedHook} name=".CopyText">
        export default {
          mounted() {
            const label = this.el.querySelector("[data-label]")
            const original = label.textContent
            const showCopied = (copied) => {
              this.el.querySelector("[data-copy-icon]").classList.toggle("hidden", copied)
              this.el.querySelector("[data-copied-icon]").classList.toggle("hidden", !copied)
            }

            this.el.addEventListener("click", async () => {
              const target = document.getElementById(this.el.dataset.target)

              try {
                await navigator.clipboard.writeText(target.textContent.trim())
                label.textContent = "Copied"
                showCopied(true)
              } catch {
                window.getSelection().selectAllChildren(target)
                label.textContent = "Selected, press copy"
              }

              clearTimeout(this.timer)
              this.timer = setTimeout(() => {
                label.textContent = original
                showCopied(false)
              }, 2000)
            })
          },
          destroyed() {
            clearTimeout(this.timer)
          }
        }
      </script>
    </button>
    """
  end
end
