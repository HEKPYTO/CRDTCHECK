defmodule Crdtcheck.InterfaceTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Interface
  alias Crdtcheck.TestSupport.{AwlwwFixture, MissingStub, SmokeEmptyJoin, SmokeLeftJoin}

  test "reference fixture passes validation" do
    assert Interface.validate(AwlwwFixture) == :ok
    assert Interface.validate!(AwlwwFixture) == :ok
  end

  test "missing callbacks are listed exactly" do
    assert {:error, error} = Interface.validate(MissingStub)

    assert error == %Interface.MissingCallbacks{
             module: MissingStub,
             missing: [
               add: 4,
               remove: 3,
               compress_dots: 1,
               join: 3,
               read: 1,
               read: 2
             ]
           }

    assert Exception.message(error) =~ "compress_dots/1"
  end

  test "validate!/1 raises the typed error" do
    assert_raise Interface.MissingCallbacks, fn -> Interface.validate!(MissingStub) end
  end

  test "smoke: join is read-idempotent and read-commutative on fixture states" do
    empty = AwlwwFixture.new()
    one = AwlwwFixture.add(:a, 1, 2, empty)
    two = AwlwwFixture.add(:a, 2, 1, empty)

    assert Interface.smoke(AwlwwFixture, [empty, one, two]) == :ok
  end

  test "smoke reports non-idempotent join" do
    assert Interface.smoke(SmokeEmptyJoin, [%{a: 1}]) == {:error, {:not_idempotent, 0}}
  end

  test "smoke reports non-commutative join" do
    assert Interface.smoke(SmokeLeftJoin, [%{a: 1}, %{a: 2}]) == {:error, :not_commutative}
  end

  test "validate on an unloaded module lists every callback" do
    assert {:error, %Interface.MissingCallbacks{missing: missing}} =
             Interface.validate(Crdtcheck.NoSuchModuleXYZ)

    assert missing == Interface.required()
  end
end
