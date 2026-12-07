defmodule Crdtcheck.InterfaceTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Interface
  alias Crdtcheck.TestSupport.{AwlwwFixture, MissingStub}

  test "correct fixture passes validation" do
    assert Interface.validate(AwlwwFixture) == :ok
    assert Interface.validate!(AwlwwFixture) == :ok
  end

  test "missing callbacks are listed exactly" do
    assert {:error, error} = Interface.validate(MissingStub)

    assert error == %Interface.MissingCallbacks{
             module: MissingStub,
             missing: [
               compress_dots: 1,
               join: 3,
               read: 1,
               read: 2,
               node_ids_in_use: 1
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
end
